// U12 device cases, registered from source_runners_android_test.dart:
// Paperback in an app-owned worker isolate on the vendored QuickJS-ng, and
// the app-process `InAppWebViewBrowserPort`.

// ignore_for_file: avoid_print

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mangabackupconverter/src/features/conversion/application/in_app_webview_browser_port.dart';
import 'package:paperback_plugin_loader/paperback_plugin_loader.dart';
import 'package:source_runtime/source_runtime.dart';
import 'package:source_runtime_android/source_runtime_android.dart';
import 'package:source_runtime_testing/source_runtime_testing.dart';

import '../packages/sources/paperback_plugin_loader/test/support/in_app_support.dart';
import '../packages/sources/paperback_plugin_loader/test/support/paperback_scenarios.dart';
import 'support/mobile_browser_server.dart';
import 'support/paperback_device_cases.dart';

late MobileBrowserTestServer _server;

const Set<String> _loopback = <String>{'127.0.0.1'};

Future<InAppWebViewBrowserPort> _startPort({
  bool allowInteraction = false,
  Set<String> allowedHosts = _loopback,
  List<String>? log,
}) async {
  final port = InAppWebViewBrowserPort(
    config: InAppWebViewBrowserConfig(
      allowInteraction: allowInteraction,
      offlineAllowedHosts: allowedHosts,
      onLog: (String l) {
        log?.add(l);
        print(l);
      },
    ),
  );
  await port.wipeAllSourceData();
  return port;
}

final class _AndroidHarness implements BrowserPortHarness {
  InAppWebViewBrowserPort? _current;

  @override
  Future<BrowserPort> start() async {
    _server.hold();
    return _current = await _startPort();
  }

  @override
  Future<void> kill() async => _current?.debugAbandon();

  @override
  Future<void> stop() async {
    _server.release();
    await _current?.dispose();
    _current = null;
  }

  @override
  Uri get pageUrl => _server.url('/page');

  @override
  Uri get redirectToFileUrl => _server.url('/to-file');

  @override
  bool get canShowInteraction => false;

  @override
  String heldScript(String resultJson) =>
      'fetch("/held").then(function (r) { return r.text(); }).then(function () { return $resultJson; })';

  @override
  Future<void> releaseHeld() async => _server.release();

  @override
  Uri get crossOriginFramePageUrl => _server.url('/framed');

  @override
  String crossOriginFramePostScript(String name, String message) =>
      'crossOriginFramePost(${jsonEncode(name)}, ${jsonEncode(message)})';
}

SourceIdentity _source(String id) => mobileBrowserSource('u12', id);

Future<InAppWebViewBrowserSession> _open(
  InAppWebViewBrowserPort port,
  String id, {
  String? ua,
}) async {
  final BrowserOutcome<BrowserSession> opened = await port.openSession(
    BrowserSessionRequest(source: _source(id), generation: 1, userAgent: ua),
  );
  expect(opened, isA<BrowserCompleted<BrowserSession>>());
  return opened.valueOrNull! as InAppWebViewBrowserSession;
}

PaperbackBrowser _paperbackBrowser(
  InAppWebViewBrowserPort port,
  SourceIdentity source,
) => PaperbackBrowser(
  port,
  source: source,
  interactionTimeout: const Duration(seconds: 30),
  resultTimeout: const Duration(seconds: 30),
);

/// Registers the U12 cases.
void registerU12Cases() {
  group('U12 Paperback in an app worker isolate', () {
    late Directory previous;
    late PaperbackRuntimeLimits limits;

    setUpAll(() async {
      previous = Directory.current;
      final String copied = copyFixtureAssetDirectory(
        'source_captures/paperback',
      );
      copyFixtureAssetDirectory('source_captures/_shared_bodies');
      Directory.current = Directory(copied).parent.parent.parent;
      expect(paperbackFixtures().existsSync(), isTrue);
      limits = await PaperbackRuntimeLimits.forCurrentDevice();
    });

    tearDownAll(() => Directory.current = previous);

    test('QuickJS-ng: the vendored build for this ABI loads and evaluates on the root and a worker isolate', () async {
      await verifyQuickJsRootAndWorker();
      expect(
        AndroidPaperbackBackend.register(_FakeProvider('paperback')),
        isA<SourceSuccess<AndroidPaperbackBackend>>(),
      );
      expect(
        AndroidPaperbackBackend.register(_FakeProvider('tachi')),
        isA<SourceFailed<AndroidPaperbackBackend>>(),
      );
    });

    registerPaperbackIsolateCoreCases(
      siteLimits: () => limits,
      includeMangahub: true,
      includeMemoryExhaustion: true,
    );

    test(
      'AE11: MangaFire 0.9 executeInWebView runs on the app-process WebView (offline replay; outcome recorded)',
      () async {
        final InAppWebViewBrowserPort port = await _startPort(
          allowedHosts: const <String>{},
        );
        try {
          final InAppSiteRun run = await runSiteInIsolate(
            'mangafire',
            limits: limits,
            port: port,
          );
          final BundleRun r = run.runs.single;
          expect(run.misses, isEmpty);
          expect(r.page1, isA<SourceFailed<SearchPage>>());
          expect(port.sessions, isEmpty);
        } finally {
          await port.dispose();
        }
      },
      timeout: const Timeout(Duration(minutes: 10)),
    );
  });

  group('U12 app-process BrowserPort', () {
    setUpAll(() async => _server = await MobileBrowserTestServer.start());
    tearDownAll(() => _server.close());

    group('contract', () {
      runBrowserPortContractSuite(
        'Android WebView (flutter_inappwebview)',
        _AndroidHarness.new,
      );
    });

    test('replay mode fails closed on non-loopback hosts', () async {
      final InAppWebViewBrowserPort port = await _startPort();
      try {
        final InAppWebViewBrowserSession s = await _open(port, 'a');
        final BrowserOutcome<BrowserPage> blocked = await s.loadUrl(
          Uri.parse('https://example.com/'),
        );
        expect(blocked, isA<BrowserNavigationFailed<BrowserPage>>());
        expect(
          await s.loadUrl(_server.url('/page')),
          isA<BrowserCompleted<BrowserPage>>(),
        );
        await s.close();
      } finally {
        await port.dispose();
      }
    });

    test('navigation: status codes, a refused connection, and the scheme policy on redirects', () async {
      final InAppWebViewBrowserPort port = await _startPort();
      try {
        final InAppWebViewBrowserSession s = await _open(port, 'a');
        final BrowserOutcome<BrowserPage> ok = await s.loadUrl(
          _server.url('/page'),
        );
        final BrowserOutcome<BrowserPage> missing = await s.loadUrl(
          _server.url('/missing'),
        );
        final BrowserOutcome<BrowserPage> gone = await s.loadUrl(
          await _server.closedPortUrl(),
        );
        final BrowserOutcome<BrowserPage> toFile = await s.loadUrl(
          _server.url('/to-file'),
        );
        expect(ok, isA<BrowserCompleted<BrowserPage>>());
        expect(missing.valueOrNull?.statusCode, 404);
        expect(gone, isA<BrowserNavigationFailed<BrowserPage>>());
        expect(toFile, isA<BrowserCapabilityUnavailable<BrowserPage>>());
        expect(s.pendingOperations, 0);
        await s.close();
      } finally {
        await port.dispose();
      }
    });

    test(
      'executeInWebView: cookies round-trip and fencing on disposal',
      () async {
        final InAppWebViewBrowserPort port = await _startPort();
        final SourceIdentity source = _source('pb');
        try {
          final PaperbackBrowser browser = _paperbackBrowser(port, source);
          final Map<String, Object?> done = await browser.execute(
            WebViewExecution(
              html: '<html><body>pb</body></html>',
              baseUrl: _server.url('/').toString(),
              inject: 'document.cookie = "made=inpage; path=/"; return document.cookie.indexOf("seeded=1") >= 0;',
              cookies: const <BrowserCookie>[
                BrowserCookie(name: 'seeded', value: '1'),
              ],
            ),
            CancellationToken.none,
          );
          expect(done['result'], isTrue);
          expect(
            <String>[
              for (final Object? c in done['cookies']! as List<Object?>)
                (c! as Map<String, Object?>)['name']! as String,
            ],
            containsAll(<String>['seeded', 'made']),
          );
          expect(port.sessions, isEmpty);

          // Backgrounded: refused cleanly.
          port.setBackgrounded(true);
          Object? background;
          try {
            await browser.execute(
              WebViewExecution(
                html: '<p>x</p>',
                baseUrl: _server.url('/').toString(),
                inject: 'return 1;',
              ),
              CancellationToken.none,
            );
          } on PaperbackBrowserException catch (e) {
            background = e.failure;
          }
          port.setBackgrounded(false);
          expect(background, isA<CancelledFailure>());
        } finally {
          await port.dispose();
        }
      },
      timeout: const Timeout(Duration(minutes: 3)),
    );
  });
}

final class _FakeProvider implements SourceProvider {
  _FakeProvider(this.ecosystem);

  @override
  final String ecosystem;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
