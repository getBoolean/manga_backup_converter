/// Typed supervisor → worker request and response payloads of worker protocol v1
/// backed by Protobuf (`proto/worker_rpc.proto`).
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:fixnum/fixnum.dart' show Int64;
import 'package:source_runtime/src/backends/proto/worker_rpc.pb.dart' as pb;
import 'package:source_runtime/src/contracts/browser_port.dart';
import 'package:source_runtime/src/contracts/identity.dart';
import 'package:source_runtime/src/contracts/source.dart';

/// A Protobuf-encodable payload.
abstract interface class ProtocolPayload {
  Uint8List toProtoBytes();
}

/// An operation with no data.
final class EmptyPayload implements ProtocolPayload {
  const EmptyPayload();

  @override
  Uint8List toProtoBytes() => Uint8List(0);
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

  final String wire;
  final bool perPackage;
  final bool requiresLoadedPackage;
}

/// A typed `req` payload whose `ok` reply decodes to [R].
sealed class WorkerRequest<R extends ProtocolPayload> implements ProtocolPayload {
  const WorkerRequest();

  WorkerOperation get operation;

  R decodeResponse(Uint8List ok);
}

// --- Shared proto conversions ------------------------------------------------

pb.ArtifactBinding artifactToProto(ArtifactBinding a) =>
    pb.ArtifactBinding(sha256: a.sha256, kind: a.kind, version: a.version);

ArtifactBinding artifactFromProto(pb.ArtifactBinding a) {
  if (a.sha256.isEmpty || a.kind.isEmpty || a.version.isEmpty) {
    throw const FormatException('ArtifactBinding is missing sha256, kind, or version');
  }
  return ArtifactBinding(sha256: a.sha256, kind: a.kind, version: a.version);
}

pb.SourceIdentity sourceIdentityToProto(SourceIdentity s) => pb.SourceIdentity(
  ecosystem: s.ecosystem,
  packageId: s.packageId,
  sourceId: s.sourceId,
  artifact: artifactToProto(s.artifact),
);

SourceIdentity sourceIdentityFromProto(pb.SourceIdentity s) {
  if (s.ecosystem.isEmpty || s.packageId.isEmpty || s.sourceId.isEmpty || !s.hasArtifact()) {
    throw const FormatException('SourceIdentity is missing required fields');
  }
  return SourceIdentity(
    ecosystem: s.ecosystem,
    packageId: s.packageId,
    sourceId: s.sourceId,
    artifact: artifactFromProto(s.artifact),
  );
}

pb.NativeMangaRef mangaRefToProto(NativeMangaRef r) => pb.NativeMangaRef(
  source: sourceIdentityToProto(r.source),
  mangaId: r.mangaId,
  settingsRevision: r.settingsRevision,
  contextJson: jsonEncode(r.context),
);

NativeMangaRef mangaRefFromProto(pb.NativeMangaRef r) {
  if (!r.hasSource() || r.mangaId.isEmpty) {
    throw const FormatException('NativeMangaRef is missing source or mangaId');
  }
  final Map<String, Object?> context = r.contextJson.isEmpty
      ? const <String, Object?>{}
      : (jsonDecode(r.contextJson) as Map<Object?, Object?>).cast<String, Object?>();
  return NativeMangaRef(
    source: sourceIdentityFromProto(r.source),
    mangaId: r.mangaId,
    settingsRevision: r.settingsRevision,
    context: context,
  );
}

pb.SettingValue _settingValueToProto(Object value) => switch (value) {
  final String s => pb.SettingValue(stringVal: s),
  final bool b => pb.SettingValue(boolVal: b),
  final int i => pb.SettingValue(intVal: Int64(i)),
  final Set<String> ss => pb.SettingValue(stringList: pb.StringList(values: ss.toList()..sort())),
  final List<String> ss => pb.SettingValue(stringList: pb.StringList(values: ss)),
  _ => throw ArgumentError('Unsupported setting value: ${value.runtimeType}'),
};

pb.SettingsPayload settingsToProto(SettingsSnapshot s) => pb.SettingsPayload(
  values: <String, pb.SettingValue>{
    for (final MapEntry<String, Object> e in s.values.entries) e.key: _settingValueToProto(e.value),
  },
  secrets: s.secrets,
  revision: s.revision,
  sources: <String, pb.SourceSettingsScope>{
    for (final MapEntry<String, SourceScopedSettings> e in s.sources.entries)
      e.key: pb.SourceSettingsScope(
        values: <String, pb.SettingValue>{
          for (final MapEntry<String, Object> v in e.value.values.entries) v.key: _settingValueToProto(v.value),
        },
        secrets: e.value.secrets,
      ),
  },
);

SourceCapabilities capabilitiesFromProto(pb.SourceCapabilities c) => SourceCapabilities(
  operations: <SourceOperation>{for (final String op in c.operations) SourceOperation.values.byName(op)},
  apiFamilies: c.apiFamilies.toSet(),
  requiresBrowser: c.requiresBrowser,
);

pb.BrowserCookie browserCookieToProto(BrowserCookie c) => pb.BrowserCookie(
  name: c.name,
  value: c.value,
  domain: c.domain,
  path: c.path,
  expires: c.expires?.toUtc().toIso8601String(),
  secure: c.secure,
  httpOnly: c.httpOnly,
);

BrowserCookie browserCookieFromProto(pb.BrowserCookie c) => BrowserCookie(
  name: c.name,
  value: c.value,
  domain: c.hasDomain() ? c.domain : null,
  path: c.hasPath() ? c.path : null,
  expires: c.hasExpires() ? DateTime.parse(c.expires) : null,
  secure: c.secure,
  httpOnly: c.httpOnly,
);

// --- Requests & Responses ----------------------------------------------------

final class HandshakeRequest extends WorkerRequest<HandshakeResponse> {
  const HandshakeRequest({required this.protocolVersions, required this.maxFrameBytes});

  final List<int> protocolVersions;
  final int maxFrameBytes;

  @override
  WorkerOperation get operation => WorkerOperation.handshake;

  @override
  Uint8List toProtoBytes() =>
      pb.HandshakeRequest(protocolVersions: protocolVersions, maxFrameBytes: Int64(maxFrameBytes)).writeToBuffer();

  @override
  HandshakeResponse decodeResponse(Uint8List ok) => HandshakeResponse.fromProto(pb.HandshakeResponse.fromBuffer(ok));
}

final class HandshakeResponse implements ProtocolPayload {
  const HandshakeResponse({
    required this.protocolVersion,
    required this.worker,
    required this.capabilities,
    this.workerVersion,
    this.pid,
    this.limits,
    this.hostCompatibility,
    this.platform,
    this.networkMode,
  });

  factory HandshakeResponse.fromProto(pb.HandshakeResponse p) {
    if (p.protocolVersion <= 0 || p.worker.isEmpty) {
      throw const FormatException('HandshakeResponse is missing protocolVersion or worker');
    }
    if (!p.hasCapabilities()) {
      throw const FormatException('HandshakeResponse is missing capabilities');
    }
    return HandshakeResponse(
      protocolVersion: p.protocolVersion,
      worker: p.worker,
      workerVersion: p.hasWorkerVersion() ? p.workerVersion : null,
      pid: p.hasPid() ? p.pid.toInt() : null,
      capabilities: WorkerCapabilities(
        apiFamilies: p.capabilities.apiFamilies.toSet(),
        browser: p.capabilities.browser,
      ),
      limits: p.hasLimits() ? WorkerReportedLimits.fromProto(p.limits) : null,
      hostCompatibility: p.hasHostCompatibility() ? p.hostCompatibility : null,
      platform: p.hasPlatform() ? p.platform : null,
      networkMode: p.hasNetworkMode() ? p.networkMode : null,
    );
  }

  final int protocolVersion;
  final String worker;
  final String? workerVersion;
  final int? pid;
  final WorkerCapabilities capabilities;
  final WorkerReportedLimits? limits;
  final String? hostCompatibility;
  final String? platform;
  final String? networkMode;

  @override
  Uint8List toProtoBytes() => pb.HandshakeResponse(
    protocolVersion: protocolVersion,
    worker: worker,
    workerVersion: workerVersion,
    pid: pid == null ? null : Int64(pid!),
    capabilities: pb.WorkerCapabilities(
      apiFamilies: capabilities.apiFamilies.toList()..sort(),
      browser: capabilities.browser,
    ),
    limits: limits?.toProto(),
    hostCompatibility: hostCompatibility,
    platform: platform,
    networkMode: networkMode,
  ).writeToBuffer();
}

final class WorkerReportedLimits implements ProtocolPayload {
  const WorkerReportedLimits({
    this.poolSize,
    this.operationDeadline,
    this.cancelGrace,
    this.interactionTimeout,
    this.shutdownGrace,
  });

  factory WorkerReportedLimits.fromProto(pb.WorkerReportedLimits p) {
    int? posInt(bool has, int v, String name) {
      if (!has) return null;
      if (v <= 0) throw FormatException('WorkerReportedLimits.$name must be positive, got $v');
      return v;
    }

    Duration? posMs(bool has, Int64 v, String name) {
      if (!has) return null;
      if (v <= 0) throw FormatException('WorkerReportedLimits.$name must be positive, got $v');
      return Duration(milliseconds: v.toInt());
    }

    return WorkerReportedLimits(
      poolSize: posInt(p.hasPoolSize(), p.poolSize, 'poolSize'),
      operationDeadline: posMs(p.hasOperationDeadlineMs(), p.operationDeadlineMs, 'operationDeadlineMs'),
      cancelGrace: posMs(p.hasCancelGraceMs(), p.cancelGraceMs, 'cancelGraceMs'),
      interactionTimeout: posMs(p.hasInteractionTimeoutMs(), p.interactionTimeoutMs, 'interactionTimeoutMs'),
      shutdownGrace: posMs(p.hasShutdownGraceMs(), p.shutdownGraceMs, 'shutdownGraceMs'),
    );
  }

  final int? poolSize;
  final Duration? operationDeadline;
  final Duration? cancelGrace;
  final Duration? interactionTimeout;
  final Duration? shutdownGrace;

  pb.WorkerReportedLimits toProto() => pb.WorkerReportedLimits(
    poolSize: poolSize,
    operationDeadlineMs: operationDeadline == null ? null : Int64(operationDeadline!.inMilliseconds),
    cancelGraceMs: cancelGrace == null ? null : Int64(cancelGrace!.inMilliseconds),
    interactionTimeoutMs: interactionTimeout == null ? null : Int64(interactionTimeout!.inMilliseconds),
    shutdownGraceMs: shutdownGrace == null ? null : Int64(shutdownGrace!.inMilliseconds),
  );

  @override
  Uint8List toProtoBytes() => toProto().writeToBuffer();
}

final class WorkerCapabilities implements ProtocolPayload {
  WorkerCapabilities({Set<String> apiFamilies = const <String>{}, this.browser = false})
    : apiFamilies = Set<String>.unmodifiable(apiFamilies);

  final Set<String> apiFamilies;
  final bool browser;

  @override
  Uint8List toProtoBytes() =>
      pb.WorkerCapabilities(apiFamilies: apiFamilies.toList()..sort(), browser: browser).writeToBuffer();
}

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
  Uint8List toProtoBytes() => pb.ArtifactPrepareRequest(
    artifact: artifactToProto(artifact),
    inputPath: inputPath,
    outputPath: outputPath,
    trustedSigners: trustedSigners,
  ).writeToBuffer();

  @override
  ArtifactPrepareResponse decodeResponse(Uint8List ok) {
    final p = pb.ArtifactPrepareResponse.fromBuffer(ok);
    if (!p.hasArtifact() || p.producer.isEmpty || p.converterVersion.isEmpty) {
      throw const FormatException('ArtifactPrepareResponse is missing required fields');
    }
    return ArtifactPrepareResponse(
      artifact: artifactFromProto(p.artifact),
      producer: p.producer,
      converterVersion: p.converterVersion,
    );
  }
}

final class ArtifactPrepareResponse implements ProtocolPayload {
  const ArtifactPrepareResponse({
    required this.artifact,
    required this.producer,
    required this.converterVersion,
  });

  final ArtifactBinding artifact;
  final String producer;
  final String converterVersion;

  @override
  Uint8List toProtoBytes() => pb.ArtifactPrepareResponse(
    artifact: artifactToProto(artifact),
    producer: producer,
    converterVersion: converterVersion,
  ).writeToBuffer();
}

final class PackageLoadRequest extends WorkerRequest<PackageLoadResponse> {
  const PackageLoadRequest({required this.artifact, required this.path, required this.settings});

  final ArtifactBinding artifact;
  final String path;
  final SettingsSnapshot settings;

  @override
  WorkerOperation get operation => WorkerOperation.packageLoad;

  @override
  Uint8List toProtoBytes() => pb.PackageLoadRequest(
    artifact: artifactToProto(artifact),
    path: path,
    settings: settingsToProto(settings),
  ).writeToBuffer();

  @override
  PackageLoadResponse decodeResponse(Uint8List ok) {
    final p = pb.PackageLoadResponse.fromBuffer(ok);
    return PackageLoadResponse(
      sources: <LoadedSource>[
        for (final pb.LoadedSource s in p.sources)
          LoadedSource(
            sourceId: s.sourceId.isNotEmpty ? s.sourceId : throw const FormatException('LoadedSource missing sourceId'),
            name: s.name.isNotEmpty ? s.name : throw const FormatException('LoadedSource missing name'),
            language: s.hasLanguage() ? s.language : null,
            capabilities: capabilitiesFromProto(s.capabilities),
          ),
      ],
    );
  }
}

final class PackageLoadResponse implements ProtocolPayload {
  PackageLoadResponse({required List<LoadedSource> sources}) : sources = List<LoadedSource>.unmodifiable(sources);

  final List<LoadedSource> sources;

  @override
  Uint8List toProtoBytes() => pb.PackageLoadResponse(
    sources: <pb.LoadedSource>[
      for (final LoadedSource s in sources)
        pb.LoadedSource(
          sourceId: s.sourceId,
          name: s.name,
          language: s.language,
          capabilities: pb.SourceCapabilities(
            operations: <String>[for (final SourceOperation op in s.capabilities.operations) op.name],
            apiFamilies: s.capabilities.apiFamilies.toList()..sort(),
            requiresBrowser: s.capabilities.requiresBrowser,
          ),
        ),
    ],
  ).writeToBuffer();
}

final class LoadedSource {
  const LoadedSource({required this.sourceId, required this.name, required this.capabilities, this.language});

  final String sourceId;
  final String name;
  final String? language;
  final SourceCapabilities capabilities;
}

final class PackageUnloadRequest extends WorkerRequest<EmptyPayload> {
  const PackageUnloadRequest();

  @override
  WorkerOperation get operation => WorkerOperation.packageUnload;

  @override
  Uint8List toProtoBytes() => Uint8List(0);

  @override
  EmptyPayload decodeResponse(Uint8List _) => const EmptyPayload();
}

final class SettingsUpdateRequest extends WorkerRequest<EmptyPayload> {
  const SettingsUpdateRequest({required this.settings});

  final SettingsSnapshot settings;

  @override
  WorkerOperation get operation => WorkerOperation.settingsUpdate;

  @override
  Uint8List toProtoBytes() => pb.SettingsUpdateRequest(settings: settingsToProto(settings)).writeToBuffer();

  @override
  EmptyPayload decodeResponse(Uint8List _) => const EmptyPayload();
}

final class WorkerSearchRequest extends WorkerRequest<WorkerSearchResponse> {
  const WorkerSearchRequest({
    required this.source,
    required this.settingsRevision,
    required this.request,
  });

  final SourceIdentity source;
  final String settingsRevision;
  final SearchRequest request;

  @override
  WorkerOperation get operation => WorkerOperation.search;

  @override
  Uint8List toProtoBytes() => pb.SearchRequest(
    source: sourceIdentityToProto(source),
    settingsRevision: settingsRevision,
    query: request.query,
    cursor: request.cursor,
  ).writeToBuffer();

  @override
  WorkerSearchResponse decodeResponse(Uint8List ok) {
    final p = pb.SearchResponse.fromBuffer(ok);
    return WorkerSearchResponse(
      hits: <WorkerSearchHit>[
        for (final pb.SearchHit h in p.hits)
          WorkerSearchHit(
            hit: SearchHit(
              ref: mangaRefFromProto(h.ref),
              title: h.title,
              coverUrl: h.hasCoverUrl() ? h.coverUrl : null,
              authors: h.authors,
            ),
            handle: h.hasHandle() ? h.handle : null,
          ),
      ],
      nextCursor: p.hasNextCursor() ? p.nextCursor : null,
      warnings: p.warnings,
    );
  }
}

final class WorkerSearchHit {
  const WorkerSearchHit({required this.hit, this.handle});

  final SearchHit hit;
  final String? handle;
}

final class WorkerSearchResponse implements ProtocolPayload {
  WorkerSearchResponse({
    required List<WorkerSearchHit> hits,
    this.nextCursor,
    List<String> warnings = const <String>[],
  }) : hits = List<WorkerSearchHit>.unmodifiable(hits),
       warnings = List<String>.unmodifiable(warnings);

  final List<WorkerSearchHit> hits;
  final String? nextCursor;
  final List<String> warnings;

  @override
  Uint8List toProtoBytes() => pb.SearchResponse(
    hits: <pb.SearchHit>[
      for (final WorkerSearchHit h in hits)
        pb.SearchHit(
          ref: mangaRefToProto(h.hit.ref),
          title: h.hit.title,
          coverUrl: h.hit.coverUrl,
          authors: h.hit.authors,
          handle: h.handle,
        ),
    ],
    nextCursor: nextCursor,
    warnings: warnings,
  ).writeToBuffer();
}

final class WorkerDetailsRequest extends WorkerRequest<WorkerDetailsResponse> {
  const WorkerDetailsRequest({
    required this.source,
    required this.settingsRevision,
    required this.ref,
    this.handle,
  });

  final SourceIdentity source;
  final String settingsRevision;
  final NativeMangaRef ref;
  final String? handle;

  @override
  WorkerOperation get operation => WorkerOperation.details;

  @override
  Uint8List toProtoBytes() => pb.DetailsRequest(
    source: sourceIdentityToProto(source),
    settingsRevision: settingsRevision,
    ref: mangaRefToProto(ref),
    handle: handle,
  ).writeToBuffer();

  @override
  WorkerDetailsResponse decodeResponse(Uint8List ok) {
    final p = pb.DetailsResponse.fromBuffer(ok);
    if (!p.hasMetadata()) throw const FormatException('DetailsResponse missing metadata');
    final pb.MangaMetadata m = p.metadata;
    final metadata = MangaMetadata(
      title: m.title,
      altTitles: m.altTitles,
      authors: m.authors,
      artists: m.artists,
      description: m.hasDescription() ? m.description : null,
      tags: m.tags,
      tagGroups: m.tagGroups.isEmpty
          ? const <MangaTagGroup>[]
          : <MangaTagGroup>[
              for (final pb.MangaTagGroup g in m.tagGroups)
                MangaTagGroup(
                  id: g.id,
                  title: g.title,
                  tags: <MangaTag>[for (final pb.MangaTag t in g.tags) MangaTag(id: t.id, title: t.title)],
                ),
            ],
      status: PublishingStatus.values.firstWhere(
        (PublishingStatus s) => s.name == m.status,
        orElse: () => PublishingStatus.unknown,
      ),
      contentRating: ContentRatingLevel.values.firstWhere(
        (ContentRatingLevel c) => c.name == m.contentRating,
        orElse: () => ContentRatingLevel.unknown,
      ),
      url: m.hasUrl() ? m.url : null,
      coverUrl: m.hasCoverUrl() ? m.coverUrl : null,
    );
    final chapters = <NativeChapter>[
      for (final pb.NativeChapter c in p.chapters)
        NativeChapter(
          chapterId: c.chapterId,
          sourceOrder: c.sourceOrder,
          context: c.contextJson.isEmpty
              ? const <String, Object?>{}
              : (jsonDecode(c.contextJson) as Map<Object?, Object?>).cast<String, Object?>(),
          title: c.hasTitle() ? c.title : null,
          chapterNumber: c.hasChapterNumber() ? c.chapterNumber : null,
          volumeNumber: c.hasVolumeNumber() ? c.volumeNumber : null,
          scanlators: c.scanlators,
          language: c.hasLanguage() ? c.language : null,
          dateUploaded: c.hasDateUploaded() ? DateTime.parse(c.dateUploaded) : null,
          url: c.hasUrl() ? c.url : null,
        ),
    ];
    return WorkerDetailsResponse(metadata: metadata, chapters: chapters);
  }
}

final class WorkerDetailsResponse implements ProtocolPayload {
  WorkerDetailsResponse({required this.metadata, required List<NativeChapter> chapters})
    : chapters = List<NativeChapter>.unmodifiable(chapters);

  final MangaMetadata metadata;
  final List<NativeChapter> chapters;

  @override
  Uint8List toProtoBytes() => pb.DetailsResponse(
    metadata: pb.MangaMetadata(
      title: metadata.title,
      altTitles: metadata.altTitles,
      authors: metadata.authors,
      artists: metadata.artists,
      description: metadata.description,
      tags: metadata.tags,
      tagGroups: <pb.MangaTagGroup>[
        for (final MangaTagGroup g in metadata.tagGroups)
          pb.MangaTagGroup(
            id: g.id,
            title: g.title,
            tags: <pb.MangaTag>[for (final MangaTag t in g.tags) pb.MangaTag(id: t.id, title: t.title)],
          ),
      ],
      status: metadata.status.name,
      contentRating: metadata.contentRating.name,
      url: metadata.url,
      coverUrl: metadata.coverUrl,
    ),
    chapters: <pb.NativeChapter>[
      for (final NativeChapter c in chapters)
        pb.NativeChapter(
          chapterId: c.chapterId,
          sourceOrder: c.sourceOrder,
          contextJson: jsonEncode(c.context),
          title: c.title,
          chapterNumber: c.chapterNumber,
          volumeNumber: c.volumeNumber,
          scanlators: c.scanlators,
          language: c.language,
          dateUploaded: c.dateUploaded?.toUtc().toIso8601String(),
          url: c.url,
        ),
    ],
  ).writeToBuffer();
}

final class DisposeRequest extends WorkerRequest<EmptyPayload> {
  DisposeRequest({required this.source, List<String>? handles})
    : handles = handles == null ? null : List<String>.unmodifiable(handles);

  final SourceIdentity source;
  final List<String>? handles;

  @override
  WorkerOperation get operation => WorkerOperation.dispose;

  @override
  Uint8List toProtoBytes() => pb.DisposeRequest(
    source: sourceIdentityToProto(source),
    handles: handles ?? const <String>[],
    hasHandles: handles != null,
  ).writeToBuffer();

  @override
  EmptyPayload decodeResponse(Uint8List _) => const EmptyPayload();
}

final class ShutdownRequest extends WorkerRequest<EmptyPayload> {
  const ShutdownRequest();

  @override
  WorkerOperation get operation => WorkerOperation.shutdown;

  @override
  Uint8List toProtoBytes() => Uint8List(0);

  @override
  EmptyPayload decodeResponse(Uint8List _) => const EmptyPayload();
}

/// Supervisor-to-worker interaction event op names.
abstract final class WorkerInteractionEvents {
  static const String startedOp = 'interaction.started';
  static const String endedOp = 'interaction.ended';
}
