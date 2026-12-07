/// Typed supervisor → worker request and response payloads of worker protocol v1
/// (KTD4).
///
/// The supervisor encodes every outgoing request (`toJson`) and strictly decodes
/// every incoming reply (`fromJson`), throwing [FormatException] on missing
/// required fields or wrong JSON types while ignoring unknown additive fields.
library;

import 'package:source_runtime/src/contracts/identity.dart';
import 'package:source_runtime/src/contracts/source.dart';

/// A JSON object payload.
abstract interface class ProtocolPayload {
  Map<String, Object?> toJson();
}

/// An operation with no data: `{}`.
final class EmptyPayload implements ProtocolPayload {
  const EmptyPayload();

  /// Accepts any object; unknown fields are ignored.
  factory EmptyPayload.fromJson(Map<String, Object?> _) => const EmptyPayload();

  @override
  Map<String, Object?> toJson() => const <String, Object?>{};
}

/// Operations the supervisor sends in `req` frames.
enum WorkerOperation {
  handshake('handshake', perPackage: false, requiresLoadedPackage: false),
  artifactPrepare('artifact.prepare', requiresLoadedPackage: false),
  packageLoad('package.load', requiresLoadedPackage: false),
  packageUnload('package.unload'),
  settingsUpdate('settings.update'),
  search('search'),
  details('details'),
  dispose('dispose'),
  shutdown('shutdown', perPackage: false, requiresLoadedPackage: false);

  const WorkerOperation(this.wire, {this.perPackage = true, this.requiresLoadedPackage = true});

  /// The frame's `op` value.
  final String wire;

  /// Whether the frame carries `pkg` and runs in that package's queue.
  final bool perPackage;

  /// Whether a worker must already hold the package to serve the operation.
  final bool requiresLoadedPackage;
}

/// A typed `req` payload whose `ok` reply decodes to [R].
sealed class WorkerRequest<R extends ProtocolPayload> implements ProtocolPayload {
  const WorkerRequest();

  WorkerOperation get operation;

  /// Decodes this operation's `ok` reply.
  R decodeResponse(Map<String, Object?> ok);
}

/// `handshake` request: the protocol versions and frame limit the supervisor
/// speaks.
final class HandshakeRequest extends WorkerRequest<HandshakeResponse> {
  const HandshakeRequest({required this.protocolVersions, required this.maxFrameBytes});

  /// Major versions the supervisor accepts; the envelope's `v`.
  final List<int> protocolVersions;
  final int maxFrameBytes;

  @override
  WorkerOperation get operation => WorkerOperation.handshake;

  @override
  HandshakeResponse decodeResponse(Map<String, Object?> ok) => HandshakeResponse.fromJson(ok);

  @override
  Map<String, Object?> toJson() => <String, Object?>{
    'protocolVersions': protocolVersions,
    'maxFrameBytes': maxFrameBytes,
  };
}

/// `handshake` reply: the version the worker chose and what it can do.
final class HandshakeResponse implements ProtocolPayload {
  const HandshakeResponse({
    required this.protocolVersion,
    required this.worker,
    required this.capabilities,
    this.workerVersion,
    this.pid,
    this.limits,
  });

  factory HandshakeResponse.fromJson(Map<String, Object?> json) => HandshakeResponse(
    protocolVersion: _int(json, 'protocolVersion'),
    worker: _string(json, 'worker'),
    workerVersion: _optString(json, 'workerVersion'),
    pid: _optInt(json, 'pid'),
    capabilities: WorkerCapabilities.fromJson(_object(json, 'capabilities')),
    limits: json['limits'] == null ? null : WorkerReportedLimits.fromJson(_object(json, 'limits')),
  );

  final int protocolVersion;
  final String worker;
  final String? workerVersion;
  final int? pid;
  final WorkerCapabilities capabilities;
  final WorkerReportedLimits? limits;

  @override
  Map<String, Object?> toJson() => <String, Object?>{
    'protocolVersion': protocolVersion,
    'worker': worker,
    'workerVersion': workerVersion,
    'pid': pid,
    'capabilities': capabilities.toJson(),
    if (limits case final WorkerReportedLimits l) 'limits': l.toJson(),
  };
}

/// The handshake's `limits` object: runtime limits reported by the worker
/// (KTD25).
final class WorkerReportedLimits implements ProtocolPayload {
  WorkerReportedLimits({
    this.poolSize,
    this.operationDeadline,
    this.cancelGrace,
    this.interactionTimeout,
    this.shutdownGrace,
    Map<String, Object?> fields = const <String, Object?>{},
  }) : fields = Map<String, Object?>.unmodifiable(<String, Object?>{
         ...fields,
         if (poolSize != null) 'poolSize': poolSize,
         if (operationDeadline != null) 'operationDeadlineMs': operationDeadline.inMilliseconds,
         if (cancelGrace != null) 'cancelGraceMs': cancelGrace.inMilliseconds,
         if (interactionTimeout != null) 'interactionTimeoutMs': interactionTimeout.inMilliseconds,
         if (shutdownGrace != null) 'shutdownGraceMs': shutdownGrace.inMilliseconds,
       });

  factory WorkerReportedLimits.fromJson(Map<String, Object?> json) => WorkerReportedLimits(
    poolSize: _optPositiveInt(json, 'poolSize'),
    operationDeadline: _optMillis(json, 'operationDeadlineMs'),
    cancelGrace: _optMillis(json, 'cancelGraceMs'),
    interactionTimeout: _optMillis(json, 'interactionTimeoutMs'),
    shutdownGrace: _optMillis(json, 'shutdownGraceMs'),
    fields: json,
  );

  final int? poolSize;
  final Duration? operationDeadline;
  final Duration? cancelGrace;
  final Duration? interactionTimeout;
  final Duration? shutdownGrace;
  final Map<String, Object?> fields;

  static Duration? _optMillis(Map<String, Object?> json, String key) {
    final int? ms = _optPositiveInt(json, key);
    return ms == null ? null : Duration(milliseconds: ms);
  }

  @override
  Map<String, Object?> toJson() => fields;
}

/// Worker-wide capabilities announced in the handshake (KTD4).
final class WorkerCapabilities implements ProtocolPayload {
  WorkerCapabilities({Set<String> apiFamilies = const <String>{}, this.browser = false})
    : apiFamilies = Set<String>.unmodifiable(apiFamilies);

  factory WorkerCapabilities.fromJson(Map<String, Object?> json) => WorkerCapabilities(
    apiFamilies: _list(json, 'apiFamilies', _asString).toSet(),
    browser: _bool(json, 'browser'),
  );

  final Set<String> apiFamilies;
  final bool browser;

  @override
  Map<String, Object?> toJson() => <String, Object?>{
    'apiFamilies': apiFamilies.toList()..sort(),
    'browser': browser,
  };
}

/// `artifact.prepare` request: verify and convert a verified input artifact
/// into the form the worker loads, writing to [outputPath].
final class ArtifactPrepareRequest extends WorkerRequest<ArtifactPrepareResponse> {
  ArtifactPrepareRequest({
    required this.artifact,
    required this.inputPath,
    required this.outputPath,
    required Iterable<String> trustedSigners,
  }) : trustedSigners = List<String>.unmodifiable(
         trustedSigners.map(ArtifactTrustAnchor.normalizeFingerprint).toSet().toList()..sort(),
       );

  final ArtifactBinding artifact;
  final String inputPath;
  final String outputPath;
  final List<String> trustedSigners;

  @override
  WorkerOperation get operation => WorkerOperation.artifactPrepare;

  @override
  ArtifactPrepareResponse decodeResponse(Map<String, Object?> ok) => ArtifactPrepareResponse.fromJson(ok);

  @override
  Map<String, Object?> toJson() => <String, Object?>{
    'artifact': artifact.toJson(),
    'inputPath': inputPath,
    'outputPath': outputPath,
    'trustedSigners': trustedSigners,
  };
}

/// `artifact.prepare` reply.
final class ArtifactPrepareResponse implements ProtocolPayload {
  const ArtifactPrepareResponse({required this.artifact, required this.producer, required this.converterVersion});

  factory ArtifactPrepareResponse.fromJson(Map<String, Object?> json) => ArtifactPrepareResponse(
    artifact: _binding(json, 'artifact'),
    producer: _string(json, 'producer'),
    converterVersion: _string(json, 'converterVersion'),
  );

  final ArtifactBinding artifact;
  final String producer;
  final String converterVersion;

  @override
  Map<String, Object?> toJson() => <String, Object?>{
    'artifact': artifact.toJson(),
    'producer': producer,
    'converterVersion': converterVersion,
  };
}

/// Settings sent to a worker or isolate: typed non-secret values, secrets,
/// per-source overrides, and the durable revision.
final class SettingsPayload with ScopedSettingsView implements ProtocolPayload {
  SettingsPayload({
    required Map<String, Object> values,
    required Map<String, String> secrets,
    required this.revision,
    Map<String, SourceScopedSettings> sources = const <String, SourceScopedSettings>{},
  }) : values = Map<String, Object>.unmodifiable(values),
       secrets = Map<String, String>.unmodifiable(secrets),
       sources = Map<String, SourceScopedSettings>.unmodifiable(sources);

  factory SettingsPayload.fromSnapshot(SettingsSnapshot snapshot) => SettingsPayload(
    values: snapshot.values,
    secrets: snapshot.secrets,
    sources: snapshot.sources,
    revision: snapshot.revision,
  );

  factory SettingsPayload.fromJson(Map<String, Object?> json) => SettingsPayload(
    values: SettingsSnapshot.valuesFromJson(_object(json, 'values')),
    secrets: _stringMap(json, 'secrets'),
    revision: _string(json, 'revision'),
    sources: json['sources'] == null
        ? const <String, SourceScopedSettings>{}
        : <String, SourceScopedSettings>{
            for (final MapEntry<String, Object?> e in _object(json, 'sources').entries)
              e.key: _scope('sources.${e.key}', e.value),
          },
  );

  @override
  final Map<String, Object> values;
  @override
  final Map<String, String> secrets;
  @override
  final Map<String, SourceScopedSettings> sources;
  final String revision;

  @override
  Map<String, Object?> toJson() => <String, Object?>{
    'values': values,
    'secrets': secrets,
    if (sources.isNotEmpty)
      'sources': <String, Object?>{
        for (final MapEntry<String, SourceScopedSettings> e in sources.entries)
          e.key: <String, Object?>{'values': e.value.values, 'secrets': e.value.secrets},
      },
    'revision': revision,
  };
}

SourceScopedSettings _scope(String key, Object? json) {
  if (json is! Map<Object?, Object?>) _bad(key, 'an object', json);
  final Map<String, Object?> scope = json.cast<String, Object?>();
  return SourceScopedSettings(
    values: scope['values'] == null
        ? const <String, Object>{}
        : SettingsSnapshot.valuesFromJson(_object(scope, 'values')),
    secrets: scope['secrets'] == null ? const <String, String>{} : _stringMap(scope, 'secrets'),
  );
}

/// `package.load` request.
final class PackageLoadRequest extends WorkerRequest<PackageLoadResponse> {
  const PackageLoadRequest({required this.artifact, required this.path, required this.settings});

  final ArtifactBinding artifact;
  final String path;
  final SettingsPayload settings;

  @override
  WorkerOperation get operation => WorkerOperation.packageLoad;

  @override
  PackageLoadResponse decodeResponse(Map<String, Object?> ok) => PackageLoadResponse.fromJson(ok);

  @override
  Map<String, Object?> toJson() => <String, Object?>{
    'artifact': artifact.toJson(),
    'path': path,
    'settings': settings.toJson(),
  };
}

/// `package.load` reply: every source the package's factory enumerated.
final class PackageLoadResponse implements ProtocolPayload {
  PackageLoadResponse({required List<LoadedSource> sources}) : sources = List<LoadedSource>.unmodifiable(sources);

  factory PackageLoadResponse.fromJson(Map<String, Object?> json) =>
      PackageLoadResponse(sources: _list(json, 'sources', (Object? s) => LoadedSource.fromJson(_asObject(s))));

  final List<LoadedSource> sources;

  @override
  Map<String, Object?> toJson() => <String, Object?>{
    'sources': <Object?>[for (final LoadedSource s in sources) s.toJson()],
  };
}

/// One source enumerated by a loaded package.
final class LoadedSource implements ProtocolPayload {
  const LoadedSource({required this.sourceId, required this.name, required this.capabilities, this.language});

  factory LoadedSource.fromJson(Map<String, Object?> json) => LoadedSource(
    sourceId: _string(json, 'sourceId'),
    name: _string(json, 'name'),
    language: _optString(json, 'language'),
    capabilities: SourceCapabilities.fromJson(_object(json, 'capabilities')),
  );

  /// Always a string; Tachi sends the decimal form of its int64 ID (KTD3).
  final String sourceId;
  final String name;
  final String? language;
  final SourceCapabilities capabilities;

  @override
  Map<String, Object?> toJson() => <String, Object?>{
    'sourceId': sourceId,
    'name': name,
    'language': language,
    'capabilities': capabilities.toJson(),
  };
}

/// `package.unload` request.
final class PackageUnloadRequest extends WorkerRequest<EmptyPayload> {
  const PackageUnloadRequest();

  @override
  WorkerOperation get operation => WorkerOperation.packageUnload;

  @override
  EmptyPayload decodeResponse(Map<String, Object?> ok) => EmptyPayload.fromJson(ok);

  @override
  Map<String, Object?> toJson() => const <String, Object?>{};
}

/// `settings.update` request.
final class SettingsUpdateRequest extends WorkerRequest<EmptyPayload> {
  const SettingsUpdateRequest({required this.settings});

  final SettingsPayload settings;

  @override
  WorkerOperation get operation => WorkerOperation.settingsUpdate;

  @override
  EmptyPayload decodeResponse(Map<String, Object?> ok) => EmptyPayload.fromJson(ok);

  @override
  Map<String, Object?> toJson() => <String, Object?>{'settings': settings.toJson()};
}

/// `search` request for one source of the package.
final class WorkerSearchRequest extends WorkerRequest<WorkerSearchResponse> {
  const WorkerSearchRequest({required this.source, required this.settingsRevision, required this.request});

  final SourceIdentity source;
  final String settingsRevision;
  final SearchRequest request;

  @override
  WorkerOperation get operation => WorkerOperation.search;

  @override
  WorkerSearchResponse decodeResponse(Map<String, Object?> ok) => WorkerSearchResponse.fromJson(ok);

  @override
  Map<String, Object?> toJson() => <String, Object?>{
    'source': source.toJson(),
    'settingsRevision': settingsRevision,
    ...request.toJson(),
  };
}

/// `search` reply: one page of hits.
final class WorkerSearchResponse implements ProtocolPayload {
  WorkerSearchResponse({required List<WorkerSearchHit> hits, this.nextCursor, List<String> warnings = const <String>[]})
    : hits = List<WorkerSearchHit>.unmodifiable(hits),
      warnings = List<String>.unmodifiable(warnings);

  factory WorkerSearchResponse.fromJson(Map<String, Object?> json) => WorkerSearchResponse(
    hits: _list(json, 'hits', (Object? h) => WorkerSearchHit.fromJson(_asObject(h))),
    nextCursor: _optString(json, 'nextCursor'),
    warnings: json['warnings'] == null ? const <String>[] : _list(json, 'warnings', _asString),
  );

  final List<WorkerSearchHit> hits;
  final String? nextCursor;
  final List<String> warnings;

  @override
  Map<String, Object?> toJson() => <String, Object?>{
    'hits': <Object?>[for (final WorkerSearchHit h in hits) h.toJson()],
    'nextCursor': nextCursor,
    'warnings': warnings,
  };
}

/// A search hit plus its optional ephemeral handle (valid only in the reply's
/// generation, KTD3).
final class WorkerSearchHit implements ProtocolPayload {
  const WorkerSearchHit({required this.hit, this.handle});

  factory WorkerSearchHit.fromJson(Map<String, Object?> json) {
    _object(json, 'ref');
    _string(json, 'title');
    return WorkerSearchHit(hit: SearchHit.fromJson(json), handle: _optString(json, 'handle'));
  }

  final SearchHit hit;
  final String? handle;

  @override
  Map<String, Object?> toJson() => <String, Object?>{...hit.toJson(), 'handle': handle};
}

/// `details` request: metadata and chapter list for [ref].
final class WorkerDetailsRequest extends WorkerRequest<WorkerDetailsResponse> {
  const WorkerDetailsRequest({required this.source, required this.settingsRevision, required this.ref, this.handle});

  final SourceIdentity source;
  final String settingsRevision;
  final NativeMangaRef ref;
  final String? handle;

  @override
  WorkerOperation get operation => WorkerOperation.details;

  @override
  WorkerDetailsResponse decodeResponse(Map<String, Object?> ok) => WorkerDetailsResponse.fromJson(ok);

  @override
  Map<String, Object?> toJson() => <String, Object?>{
    'source': source.toJson(),
    'settingsRevision': settingsRevision,
    'ref': ref.toJson(),
    'handle': handle,
  };
}

/// `details` reply: a complete fetch.
final class WorkerDetailsResponse implements ProtocolPayload {
  WorkerDetailsResponse({required this.metadata, required List<NativeChapter> chapters})
    : chapters = List<NativeChapter>.unmodifiable(chapters);

  factory WorkerDetailsResponse.fromJson(Map<String, Object?> json) {
    final Map<String, Object?> metadata = _object(json, 'metadata');
    _string(metadata, 'title');
    return WorkerDetailsResponse(
      metadata: MangaMetadata.fromJson(metadata),
      chapters: _list(json, 'chapters', (Object? c) {
        final Map<String, Object?> chapter = _asObject(c);
        _string(chapter, 'chapterId');
        _int(chapter, 'sourceOrder');
        return NativeChapter.fromJson(chapter);
      }),
    );
  }

  final MangaMetadata metadata;
  final List<NativeChapter> chapters;

  @override
  Map<String, Object?> toJson() => <String, Object?>{
    'metadata': metadata.toJson(),
    'chapters': <Object?>[for (final NativeChapter c in chapters) c.toJson()],
  };
}

/// `dispose` request: drop ephemeral handles of [source].
final class DisposeRequest extends WorkerRequest<EmptyPayload> {
  DisposeRequest({required this.source, List<String>? handles})
    : handles = handles == null ? null : List<String>.unmodifiable(handles);

  final SourceIdentity source;
  final List<String>? handles;

  @override
  WorkerOperation get operation => WorkerOperation.dispose;

  @override
  EmptyPayload decodeResponse(Map<String, Object?> ok) => EmptyPayload.fromJson(ok);

  @override
  Map<String, Object?> toJson() => <String, Object?>{'source': source.toJson(), 'handles': handles};
}

/// `shutdown` request: reply, flush, and exit.
final class ShutdownRequest extends WorkerRequest<EmptyPayload> {
  const ShutdownRequest();

  @override
  WorkerOperation get operation => WorkerOperation.shutdown;

  @override
  EmptyPayload decodeResponse(Map<String, Object?> ok) => EmptyPayload.fromJson(ok);

  @override
  Map<String, Object?> toJson() => const <String, Object?>{};
}

/// `interaction.started` event (supervisor → worker): pauses engine deadlines
/// while a visible interaction of [of] is in progress.
final class WorkerInteractionStarted implements ProtocolPayload {
  const WorkerInteractionStarted({required this.of, required this.timeout});

  static const String op = 'interaction.started';

  final String of;
  final Duration timeout;

  @override
  Map<String, Object?> toJson() => <String, Object?>{'of': of, 'timeoutMs': timeout.inMilliseconds};
}

/// `interaction.ended` event (supervisor → worker): resumes engine deadlines
/// for [of].
final class WorkerInteractionEnded implements ProtocolPayload {
  const WorkerInteractionEnded({required this.of, required this.paused});

  static const String op = 'interaction.ended';

  final String of;
  final Duration paused;

  @override
  Map<String, Object?> toJson() => <String, Object?>{'of': of, 'pausedMs': paused.inMilliseconds};
}

// -----------------------------------------------------------------------------
// Strict JSON field readers
// -----------------------------------------------------------------------------

Never _bad(String key, String expected, Object? value) =>
    throw FormatException('Field "$key" must be $expected, got ${value == null ? 'null' : value.runtimeType}');

String _string(Map<String, Object?> json, String key) => switch (json[key]) {
  final String s => s,
  final Object? v => _bad(key, 'a string', v),
};

String? _optString(Map<String, Object?> json, String key) => switch (json[key]) {
  null => null,
  final String s => s,
  final Object v => _bad(key, 'a string or null', v),
};

int _int(Map<String, Object?> json, String key) => switch (json[key]) {
  final int i => i,
  final Object? v => _bad(key, 'an integer', v),
};

int? _optInt(Map<String, Object?> json, String key) => switch (json[key]) {
  null => null,
  final int i => i,
  final Object v => _bad(key, 'an integer or null', v),
};

int? _optPositiveInt(Map<String, Object?> json, String key) => switch (json[key]) {
  null => null,
  final int i when i > 0 => i,
  final Object v => _bad(key, 'a positive integer or null', v),
};

bool _bool(Map<String, Object?> json, String key) => switch (json[key]) {
  final bool b => b,
  final Object? v => _bad(key, 'a boolean', v),
};

Map<String, Object?> _object(Map<String, Object?> json, String key) => switch (json[key]) {
  final Map<Object?, Object?> m => m.cast<String, Object?>(),
  final Object? v => _bad(key, 'an object', v),
};

Map<String, String> _stringMap(Map<String, Object?> json, String key) => <String, String>{
  for (final MapEntry<String, Object?> e in _object(json, key).entries)
    e.key: switch (e.value) {
      final String s => s,
      final Object? v => _bad('$key.${e.key}', 'a string', v),
    },
};

List<T> _list<T>(Map<String, Object?> json, String key, T Function(Object? item) item) => switch (json[key]) {
  final List<Object?> l => <T>[for (final Object? e in l) item(e)],
  final Object? v => _bad(key, 'an array', v),
};

ArtifactBinding _binding(Map<String, Object?> json, String key) {
  final Map<String, Object?> b = _object(json, key);
  return ArtifactBinding(sha256: _string(b, 'sha256'), kind: _string(b, 'kind'), version: _string(b, 'version'));
}

String _asString(Object? v) => v is String ? v : _bad('item', 'a string', v);

Map<String, Object?> _asObject(Object? v) =>
    v is Map<Object?, Object?> ? v.cast<String, Object?>() : _bad('item', 'an object', v);
