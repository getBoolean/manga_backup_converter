import 'dart:async';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:manga_backup_core/manga_backup_core.dart';
import 'package:paperback_plugin_loader/paperback_plugin_loader.dart';
import 'package:source_loaders/src/provider_plugin_loader.dart';
import 'package:source_runtime/source_runtime.dart';

/// Paperback loader: lists repository catalogs and opens each bundle through
/// [PaperbackSourceProvider] (running QuickJS in a dedicated worker isolate),
/// reaching the pipeline through [SessionPluginSource].
class PaperbackPluginLoader extends ProviderPluginLoader<PaperbackExtensionEntry> {
  PaperbackPluginLoader({
    required this.client,
    required ArtifactCache artifacts,
    http.Client? siteClient,
    BrowserPort? browserPort,
    Duration? interactionTimeout,
    PaperbackRuntimeLimits? limits,
    BackgroundGate? gate,
    void Function(String line)? onLog,
    this._trust,
    super.onSettings,
    super.settingsFor,
    super.cache,
  }) {
    _rawProvider = PaperbackSourceProvider(
      client: client,
      siteClient: siteClient,
      cache: artifacts,
      browserPort: browserPort,
      interactionTimeout: interactionTimeout,
      limits: limits,
      onLog: onLog,
      trust: (Uri key, String fingerprint) async =>
          await _trust?.check('paperback', key, fingerprint) ??
          (_trust == null ? const TrustFailure(TrustFailureReason.firstSeen, 'No trust gate in this run') : null),
    );
    _openProvider = gate == null ? _rawProvider : gate.provider(_rawProvider);
  }

  final http.Client client;
  RepositoryTrustGate? _trust;
  late final PaperbackSourceProvider _rawProvider;
  late final SourceProvider _openProvider;

  @override
  Future<List<ExtensionEntry>> fetchExtensionLists(
    List<String> repoUrls, {
    void Function(String)? onWarning,
    RepositoryTrustGate? trust,
  }) async {
    _trust = trust ?? _trust;
    final entries = <ExtensionEntry>[];
    for (final url in repoUrls) {
      final SourceOutcome<PaperbackCatalog> catalog = await _rawProvider.fetchCatalog(Uri.parse(url));
      switch (catalog) {
        case SourceFailed<PaperbackCatalog>(:final SourceFailure failure):
          onWarning?.call('Failed to fetch repo $url: ${failure.message}');
        case SourceSuccess<PaperbackCatalog>(:final PaperbackCatalog value):
          entries.addAll(value.entries.map(entryOf));
      }
    }
    return entries;
  }

  /// The [PaperbackExtensionEntry] for a catalog entry.
  static PaperbackExtensionEntry entryOf(PaperbackCatalogEntry e) => PaperbackExtensionEntry(
    id: e.packageId,
    name: e.name,
    sourceId: e.sourceId,
    version: e.version,
    repository: e.repository.toString(),
    bundleUrl: e.bundleUrl.toString(),
    apiFamily: e.family.wire,
    languages: e.languages,
    contentRating: e.contentRating,
  );

  PaperbackCatalogEntry _catalogEntry(PaperbackExtensionEntry entry) =>
      _rawProvider.entryFor(entry.id) ??
      PaperbackCatalogEntry(
        repository: Uri.parse(entry.repository),
        family: PaperbackApiFamily.fromWire(entry.apiFamily) ?? PaperbackApiFamily.v09,
        sourceId: entry.sourceId,
        name: entry.name,
        version: entry.version,
        bundleUrl: Uri.parse(entry.bundleUrl),
        contentRating: entry.contentRating,
        languages: entry.languages,
      );

  @override
  Future<SourceOutcome<Uint8List>> download(PaperbackExtensionEntry entry) =>
      _rawProvider.downloadBundle(_catalogEntry(entry));

  @override
  Future<SourceOutcome<List<PluginSource>>> open(
    PaperbackExtensionEntry entry,
    Uint8List bytes,
    SettingsSnapshot settings,
    ConversionOwner? owner,
  ) => _rawProvider
      .admit(_catalogEntry(entry), bytes)
      .andThen((ArtifactLease lease) => _openAdmitted(lease, settings, owner));

  Future<SourceOutcome<List<PluginSource>>> _openAdmitted(
    ArtifactLease lease,
    SettingsSnapshot settings,
    ConversionOwner? owner,
  ) async {
    switch (await _openProvider.openPackage(lease, settings)) {
      case SourceFailed<SourcePackage>(:final SourceFailure failure):
        lease.release();
        return SourceFailed<List<PluginSource>>(failure);
      case SourceSuccess<SourcePackage>(value: final SourcePackage package):
        final closer = _PackageCloser(package, lease);
        return ProviderPluginLoader.adoptPackage(
          package,
          owner,
          close: closer.close,
          plugins: (List<SourceSession> sessions) => <PluginSource>[
            SessionPluginSource(sessions.first, onDispose: closer.close),
          ],
        );
    }
  }
}

final class _PackageCloser {
  _PackageCloser(this._package, this._lease);

  final SourcePackage _package;
  final ArtifactLease _lease;
  Future<void>? _closing;

  Future<void> close() => _closing ??= () async {
    await _package.close();
    _lease.release();
  }();
}
