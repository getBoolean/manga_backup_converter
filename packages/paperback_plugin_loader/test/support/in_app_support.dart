// Shared by test/in_app_backend_contract_test.dart and the mobile Paperback
// integration tests. No dependency on package:test.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:paperback_plugin_loader/paperback_plugin_loader.dart';
import 'package:source_runtime/source_runtime.dart';
import 'package:source_runtime_testing/capture.dart';

import 'paperback_scenarios.dart';

/// A self-contained PB 0.9 bundle whose `getSearchResults` tests deadline,
/// memory, microtask-loop, and hanging-fetch enforcement inside an isolate.
final Uint8List loopTestBundleBytes = utf8.encode('''
var source=(function(e){
  e.Loop = {
    async getSearchResults(query) {
      var mode = query.title;
      if (mode === 'sync') { for (;;) {} }
      if (mode === 'jobs') { return new Promise(function () { (function f() { Promise.resolve().then(f); })(); }); }
      if (mode === 'host') { await Application.scheduleRequest({ url: 'https://hang.invalid/', method: 'GET' }); }
      if (mode === 'memory') { var a = []; for (;;) { a.push(new Array(4096).fill(a.length)); } }
      return { items: [{ mangaId: 'ok:' + mode, title: 'ok:' + mode }] };
    },
    async getMangaDetails(id) { return { id: id, mangaInfo: { primaryTitle: id } }; },
    async getChapters() { return []; }
  };
  return e;
})({});
''');

/// HTTP client whose requests never complete (for testing host-wait deadlines).
final class HangingHttpClient extends http.BaseClient {
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) => Completer<http.StreamedResponse>().future;
}

/// Spawns and loads [loopTestBundleBytes] in a [PaperbackIsolateHost].
Future<PaperbackIsolateHost> startLoopIsolate({required PaperbackRuntimeLimits limits, http.Client? client}) async {
  final PaperbackIsolateHost host = await PaperbackIsolateHost.spawn(
    limits: limits,
    http: PaperbackHttp(client ?? HangingHttpClient()),
  );
  final binding = ArtifactBinding(
    sha256: bundleDigest(loopTestBundleBytes),
    kind: PaperbackApiFamily.v09.artifactKind,
    version: '1.0.0',
  );
  final SourceOutcome<({PaperbackApiFamily family, List<PaperbackLoadedSource> sources})> loaded = await host.load(
    bytes: loopTestBundleBytes,
    binding: binding,
    settings: SettingsPayload.fromSnapshot(SettingsSnapshot()),
    apiFamily: PaperbackApiFamily.v09.wire,
  );
  if (loaded case SourceFailed(:final SourceFailure failure)) {
    await host.close();
    throw StateError('Failed to load loop bundle: $failure');
  }
  return host;
}

/// What one site scenario produced through the isolate provider.
final class InAppSiteRun {
  InAppSiteRun(this.runs, this.log, this.served, this.misses);

  final List<BundleRun> runs;
  final List<String> log;
  final List<String> served;
  final List<String> misses;
}

/// Runs [site]'s qualification scenario (`runSiteScenario`) through
/// [PaperbackSourceProvider] → [PaperbackIsolateHost] → QuickJS, replaying
/// the committed capture.
Future<InAppSiteRun> runSiteInIsolate(
  String site, {
  required PaperbackRuntimeLimits limits,
  Duration interactionTimeout = const Duration(seconds: 30),
  BrowserPort? port,
}) async {
  final captures = '${paperbackFixtures().path}/$site';
  final log = <String>[];
  final repos = <PinnedRepository>[for (final PinnedBundle b in captureSites[site]!) PinnedRepository.load(b.repoDir)];
  final replay = MultiReplayHttpClient.load(<Directory>[Directory(captures)]);
  final Directory cache = Directory.systemTemp.createTempSync('paperback_in_app');
  final provider = PaperbackSourceProvider(
    client: replay,
    siteClient: replay,
    cache: ArtifactCache(cache),
    trust: PinnedRepository.pinnedTrust(repos),
    browserPort: port,
    interactionTimeout: interactionTimeout,
    limits: limits,
    onLog: log.add,
  );
  try {
    final List<BundleRun> runs = await runSiteScenario(provider, site);
    return InAppSiteRun(
      runs,
      log,
      <String>[for (final CaptureKey k in replay.served) k.url],
      <String>[for (final CaptureKey k in replay.misses) '${k.method} ${k.url}'],
    );
  } finally {
    cache.deleteSync(recursive: true);
  }
}

/// Bytes of [length] for binary round-trip checks.
Uint8List byteRamp(int length) => Uint8List.fromList(List<int>.generate(length, (int i) => i & 0xff));
