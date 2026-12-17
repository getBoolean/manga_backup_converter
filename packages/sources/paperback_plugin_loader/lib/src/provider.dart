import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:paperback_plugin_loader/src/admission.dart';
import 'package:paperback_plugin_loader/src/catalog.dart';
import 'package:paperback_plugin_loader/src/host/network.dart';
import 'package:paperback_plugin_loader/src/paperback_runtime.dart';
import 'package:paperback_plugin_loader/src/runtime/paperback_isolate.dart';
import 'package:paperback_plugin_loader/src/runtime/runtime_limits.dart';
import 'package:source_runtime/source_runtime.dart';

/// Decides whether a bundle may run, asked for its `(trustKey, fingerprint)`
/// pair (KTD6): `null` admits it, a [TrustFailure] refuses it with its reason.
typedef PaperbackTrustCheck = Future<TrustFailure?> Function(Uri trustKey, String fingerprint);

/// The cache profile of admitted Paperback bundles.
ArtifactProfile paperbackArtifactProfile(PaperbackApiFamily family) =>
    ArtifactProfile(producer: 'paperback-bundle', converterVersion: '1', hostCompatibility: family.wire);

/// Paperback [SourceProvider]: discovers repository catalogs, admits bundles
/// through trust and digest checks into the artifact cache, and runs each
/// opened bundle in a dedicated QuickJS worker isolate (like Aidoku).
final class PaperbackSourceProvider implements SourceProvider {
  PaperbackSourceProvider({
    required this.client,
    required this.cache,
    required this.trust,
    http.Client? siteClient,
    this.browserPort,
    this.interactionTimeout,
    PaperbackRuntimeLimits? limits,
    this.cloudflareAutoSolveWait = paperbackCloudflareAutoSolveWait,
    this.onLog,
  }) : _siteClient = siteClient ?? client,
       limits = limits ?? PaperbackRuntimeLimits.defaults();

  /// Fetches catalogs and bundles.
  final http.Client client;
  final http.Client _siteClient;
  final ArtifactCache cache;
  final PaperbackTrustCheck trust;
  final BrowserPort? browserPort;
  final Duration? interactionTimeout;
  final PaperbackRuntimeLimits limits;
  final Duration cloudflareAutoSolveWait;
  final void Function(String line)? onLog;

  final Map<String, PaperbackCatalogEntry> _admitted = <String, PaperbackCatalogEntry>{};
  final Map<String, PaperbackCatalogEntry> _entries = <String, PaperbackCatalogEntry>{};

  @override
  String get ecosystem => 'paperback';

  /// Fetches and parses [repository]'s catalog.
  Future<SourceOutcome<PaperbackCatalog>> fetchCatalog(Uri repository, {CancellationToken? cancel}) async {
    final Uri url = PaperbackCatalog.catalogUrl(repository);
    try {
      final http.Response response = await client.get(url);
      if (response.statusCode != 200) {
        return SourceFailed<PaperbackCatalog>(SourceErrorFailure('Catalog $url answered HTTP ${response.statusCode}'));
      }
      final PaperbackCatalog catalog = PaperbackCatalog.parse(repository, utf8.decode(response.bodyBytes));
      for (final PaperbackCatalogEntry e in catalog.entries) {
        _entries[e.packageId] = e;
      }
      return SourceSuccess<PaperbackCatalog>(catalog);
    } on FormatException catch (e) {
      return SourceFailed<PaperbackCatalog>(UnsupportedApiFailure('Catalog $url: ${e.message}'));
    } on Object catch (e) {
      return SourceFailed<PaperbackCatalog>(SourceErrorFailure('Catalog $url could not be fetched: $e'));
    }
  }

  /// The catalog entry behind a package ID seen by [fetchCatalog].
  PaperbackCatalogEntry? entryFor(String packageId) => _entries[packageId];

  /// Downloads [entry]'s bundle from its installation entry point.
  Future<SourceOutcome<Uint8List>> downloadBundle(PaperbackCatalogEntry entry) async {
    try {
      final http.Response response = await client.get(entry.bundleUrl);
      if (response.statusCode != 200) {
        return SourceFailed<Uint8List>(
          SourceErrorFailure('Bundle ${entry.bundleUrl} answered HTTP ${response.statusCode}'),
        );
      }
      return SourceSuccess<Uint8List>(response.bodyBytes);
    } on Object catch (e) {
      return SourceFailed<Uint8List>(SourceErrorFailure('Bundle ${entry.bundleUrl} could not be fetched: $e'));
    }
  }

  /// Admits [bytes] as [entry]'s bundle: trust check, static family check, and
  /// staging in the cache. Nothing is evaluated.
  Future<SourceOutcome<ArtifactLease>> admit(PaperbackCatalogEntry entry, Uint8List bytes) async {
    final binding = ArtifactBinding(
      sha256: bundleDigest(bytes),
      kind: entry.family.artifactKind,
      version: entry.version,
    );
    try {
      final ArtifactLease lease = await cache.admit(
        bytes,
        binding: binding,
        profile: paperbackArtifactProfile(entry.family),
        verifier: (Uint8List b, ArtifactBinding a) => _verify(entry, b, a),
      );
      _admitted[binding.sha256] = entry;
      return SourceSuccess<ArtifactLease>(lease);
    } on BundleAdmissionException catch (e) {
      return SourceFailed<ArtifactLease>(e.failure);
    } on ArtifactIntegrityException catch (e) {
      return SourceFailed<ArtifactLease>(ArtifactIncompatibleFailure(e.message));
    }
  }

  Future<void> _verify(PaperbackCatalogEntry entry, Uint8List bytes, ArtifactBinding binding) async {
    final PaperbackApiFamily family = admitBundle(bytes, binding);
    final Uri key = bundleTrustKey(entry.repository, entry.sourceId);
    final String fingerprint = bundleTrustFingerprint(family, binding.sha256);
    final TrustFailure? refused = await trust(key, fingerprint);
    if (refused != null) {
      throw BundleAdmissionException(
        TrustFailure(refused.reason, 'The bundle for ${entry.packageId} (${binding.sha256}): ${refused.message}'),
      );
    }
  }

  @override
  Future<SourceOutcome<SourcePackage>> openPackage(
    VerifiedArtifact artifact,
    SettingsSnapshot settings, {
    CancellationToken? cancel,
  }) async {
    final PaperbackCatalogEntry? entry = _admitted[artifact.binding.sha256];
    if (artifact is! ArtifactLease || entry == null) {
      return const SourceFailed<SourcePackage>(
        TrustFailure(
          TrustFailureReason.firstSeen,
          'Paperback bundles must be admitted through PaperbackSourceProvider.admit',
        ),
      );
    }
    final Uint8List bytes;
    try {
      bytes = await artifact.readVerified();
    } on Object catch (e) {
      return SourceFailed<SourcePackage>(ArtifactIncompatibleFailure('Could not read verified bundle: $e'));
    }
    final BrowserPort? port = browserPort;
    final PaperbackHostBrowser? browser = port == null
        ? null
        : PaperbackHostBrowser.overPort(
            port,
            identityFor: (String sourceId) => SourceIdentity(
              ecosystem: ecosystem,
              packageId: entry.packageId,
              sourceId: sourceId,
              artifact: artifact.binding,
            ),
            resultTimeout: limits.operationDeadline,
            interactionTimeout: interactionTimeout,
            cloudflareAutoSolveWait: cloudflareAutoSolveWait,
          );
    final PaperbackIsolateHost isolateHost = await PaperbackIsolateHost.spawn(
      limits: limits,
      http: PaperbackHttp(_siteClient),
      browser: browser,
      onLog: onLog,
    );
    final SourceOutcome<({PaperbackApiFamily family, List<PaperbackLoadedSource> sources})> loaded = await isolateHost
        .load(
          bytes: bytes,
          binding: artifact.binding,
          settings: settings,
          apiFamily: entry.family.wire,
          cancel: cancel,
        );
    switch (loaded) {
      case SourceFailed<({PaperbackApiFamily family, List<PaperbackLoadedSource> sources})>(
        :final SourceFailure failure,
      ):
        await isolateHost.close();
        return SourceFailed<SourcePackage>(failure);
      case SourceSuccess<({PaperbackApiFamily family, List<PaperbackLoadedSource> sources})>(:final value):
        final bool usesBrowser = _mentions(bytes, 'executeInWebView');
        final bool bypasses = _mentions(bytes, 'getCloudflareBypassRequestAsync');
        final pkg = _PaperbackPackage(
          isolateHost,
          entry.packageId,
          value.family,
          settings.revision,
        );
        pkg.sessions.addAll(<SourceSession>[
          for (final PaperbackLoadedSource s in value.sources)
            _PaperbackSession(
              package: pkg,
              identity: SourceIdentity(
                ecosystem: ecosystem,
                packageId: entry.packageId,
                sourceId: s.sourceId,
                artifact: artifact.binding,
              ),
              displayName: entry.name,
              capabilities: SourceCapabilities(
                operations: <SourceOperation>{
                  SourceOperation.search,
                  SourceOperation.mangaDetails,
                  SourceOperation.chapterList,
                  SourceOperation.settings,
                  if ((usesBrowser || bypasses) && port != null) SourceOperation.browser,
                },
                apiFamilies: <String>{value.family.wire},
                requiresBrowser: usesBrowser,
              ),
            ),
        ]);
        return SourceSuccess<SourcePackage>(pkg);
    }
  }

  static bool _mentions(Uint8List bytes, String needle) {
    final List<int> n = needle.codeUnits;
    outer:
    for (var i = 0; i + n.length <= bytes.length; i++) {
      for (var j = 0; j < n.length; j++) {
        if (bytes[i + j] != n[j]) continue outer;
      }
      return true;
    }
    return false;
  }
}

final class _PaperbackPackage implements SourcePackage {
  _PaperbackPackage(this.host, this.packageId, this.family, this.settingsRevision);

  final PaperbackIsolateHost host;

  @override
  final String packageId;

  final PaperbackApiFamily family;
  String settingsRevision;

  @override
  final List<SourceSession> sessions = <SourceSession>[];

  bool _closed = false;
  bool get isClosed => _closed;

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    await host.close();
  }
}

final class _PaperbackSession implements ReaderSourceSession {
  _PaperbackSession({
    required this.package,
    required this.identity,
    required this.displayName,
    required this.capabilities,
  });

  final _PaperbackPackage package;

  @override
  final SourceIdentity identity;

  @override
  final String displayName;

  @override
  final SourceCapabilities capabilities;

  @override
  String get settingsRevision => package.settingsRevision;

  bool _closed = false;

  SourceFailed<T>? _checkOpen<T>() =>
      _closed || package.isClosed ? SourceFailed<T>(const CancelledFailure('Paperback session is closed')) : null;

  Future<SourceOutcome<void>> updateSettings(SettingsSnapshot settings, {CancellationToken? cancel}) async {
    if (_checkOpen<void>() case final SourceFailed<void> closed) return closed;
    final SourceOutcome<void> updated = await package.host.updateSettings(
      settings,
      cancel: cancel,
    );
    if (updated is SourceSuccess<void>) package.settingsRevision = settings.revision;
    return updated;
  }

  @override
  Future<SourceOutcome<SearchPage>> search(SearchRequest request, {CancellationToken? cancel}) async {
    if (_checkOpen<SearchPage>() case final SourceFailed<SearchPage> closed) return closed;
    final String rev = package.settingsRevision;
    final SourceOutcome<PaperbackSearchPage> page = await package.host.search(
      identity.sourceId,
      request.query,
      request.cursor,
      cancel: cancel,
    );
    return page.map(
      (PaperbackSearchPage p) => SearchPage(
        hits: <SearchHit>[
          for (final Map<String, Object?> item in p.items)
            SearchHit(
              ref: NativeMangaRef(
                source: identity,
                mangaId: item['mangaId']! as String,
                settingsRevision: rev,
                context: <String, Object?>{
                  'apiFamily': package.family.wire,
                  if (item['subtitle'] != null) 'subtitle': item['subtitle'],
                },
              ),
              title: item['title'] as String? ?? item['mangaId']! as String,
              coverUrl: item['imageUrl'] as String?,
            ),
        ],
        nextCursor: p.items.isEmpty ? null : p.nextCursor,
      ),
    );
  }

  @override
  Future<SourceOutcome<MangaSnapshot>> fetchManga(NativeMangaRef ref, {CancellationToken? cancel}) async {
    if (_checkOpen<MangaSnapshot>() case final SourceFailed<MangaSnapshot> closed) return closed;
    if (ref.source != identity) {
      return SourceFailed<MangaSnapshot>(
        StaleReferenceFailure('Reference is bound to ${ref.source}, session is for $identity'),
      );
    }
    if (ref.settingsRevision != package.settingsRevision) {
      return const SourceFailed<MangaSnapshot>(
        StaleReferenceFailure('Reference was created under a different settings revision'),
      );
    }
    final SourceOutcome<Map<String, Object?>> details = await package.host.details(
      identity.sourceId,
      ref.mangaId,
      cancel: cancel,
    );
    return details.map(
      (Map<String, Object?> d) => MangaSnapshot(
        ref: ref,
        metadata: metadataOf(d),
        chapters: chaptersOf(d, package.family),
      ),
    );
  }

  @override
  Future<SourceOutcome<SearchPage>> browse(BrowseRequest request, {CancellationToken? cancel}) async =>
      SourceFailed<SearchPage>(capabilities.unavailable(SourceOperation.browse));

  @override
  Future<SourceOutcome<List<CatalogListing>>> fetchListings({CancellationToken? cancel}) async =>
      SourceFailed<List<CatalogListing>>(capabilities.unavailable(SourceOperation.browse));

  @override
  Future<SourceOutcome<List<SourceFilterDescriptor>>> fetchFilters({CancellationToken? cancel}) async =>
      SourceFailed<List<SourceFilterDescriptor>>(capabilities.unavailable(SourceOperation.filters));

  @override
  Future<SourceOutcome<ChapterPageList>> fetchChapterPages(
    NativeMangaRef manga,
    NativeChapter chapter, {
    CancellationToken? cancel,
  }) async => SourceFailed<ChapterPageList>(capabilities.unavailable(SourceOperation.chapterPages));

  @override
  Future<void> close() async {
    _closed = true;
  }
}
