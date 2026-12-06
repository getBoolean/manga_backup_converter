// Runs the reusable BrowserPort contract suite (source_runtime_testing)
// against the real desktop helper on this host's engine.
@TestOn('vm')
// Each test starts real WebView2 processes; parallel test files slow them.
@Timeout.factor(4)
library;

import 'dart:io';

import 'package:source_runtime_testing/source_runtime_testing.dart';
import 'package:test/scaffolding.dart';

import 'support/helper_fixture.dart';

Future<void> main() async {
  final File? helper = await builtHelper();
  if (helper == null) {
    test('desktop helper contract suite', () {}, skip: 'helper not built: $helperUnavailableReason');
    return;
  }
  late FixtureServer server;
  late Directory dataRoot;
  setUpAll(() async {
    server = await FixtureServer.start();
    dataRoot = await Directory.systemTemp.createTemp('dwv-contract-');
  });
  tearDownAll(() async {
    await server.close();
    try {
      await dataRoot.delete(recursive: true);
    } on FileSystemException {
      // A helper's browser process may still hold its directory briefly.
    }
  });
  runBrowserPortContractSuite(
    'desktop helper (${Platform.operatingSystem})',
    () => DesktopBrowserPortHarness(helper, server, dataRoot),
    knownFailures: Platform.isLinux ? webKitGtkKnownFailures : const <String, String>{},
  );
}

/// Contract tests the WebKitGTK helper cannot pass yet (WebKitGTK 2.50;
/// docs/source-runners.md, *Linux known failures*). Each is a WebKitGTK API
/// gap, not a weaker contract: the other engines still run every test.
const Map<String, String> webKitGtkKnownFailures = <String, String>{
  'refuses a redirect to file://':
      'WebKitGTK stalls an http redirect to file:// without any signal (no decide-policy, load-failed, '
      'redirect load event or resource failure), so the helper cannot report the refusal; the file is not '
      'loaded, and the load ends cancelled when the session closes',
  'run at document start in the top frame and a same-origin child frame':
      "WebKitGTK's script message signal does not identify the posting frame, so every start script "
      '(including page-start scripts) is injected into the top frame only (L1)',
};
