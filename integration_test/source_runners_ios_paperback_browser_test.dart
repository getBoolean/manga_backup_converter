// U10 iOS device cases: local Paperback execution in an in-app worker isolate
// (QuickJS-ng built for iOS) and the WKWebView BrowserPort (KTD13, KTD20).
// U9's Tachi cases live in source_runners_ios_tachi_test.dart.
//
// Run on an iOS Simulator (evidence is labelled "simulator"):
//
//   flutter test integration_test/source_runners_ios_paperback_browser_test.dart \
//     -d <udid> --dart-define=SRT_REPO_ROOT=$PWD
//
// The Paperback cases replay the committed captures under
// fixtures/source_captures/paperback/, read from SRT_REPO_ROOT on the host
// filesystem (the Simulator shares it), so no capture or bundle is ever
// packaged into the app. A physical iPhone needs another, still test-only,
// delivery of those files (see docs/validation/source-runners/ios/README.md).
// No case contacts a server: Paperback HTTP is served from captures and every
// WKWebView session in these tests runs with a content rule list that blocks
// all network loads except the loopback server the test itself starts.
// ignore_for_file: do_not_use_environment, avoid_print
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:mangabackupconverter/src/features/conversion/application/in_app_webview_browser_port.dart';
import 'package:paperback_plugin_loader/paperback_plugin_loader.dart';
import 'package:source_runtime/source_runtime.dart';
import 'package:source_runtime_testing/source_runtime_testing.dart';

import '../packages/paperback_plugin_loader/test/support/in_app_support.dart';
import '../packages/paperback_plugin_loader/test/support/paperback_scenarios.dart';
import 'support/mobile_browser_server.dart';
import 'support/paperback_device_cases.dart';

const String _repoRoot = String.fromEnvironment('SRT_REPO_ROOT');

PaperbackRuntimeLimits _limits({
  Duration deadline = const Duration(minutes: 15),
}) => paperbackLoopLimits(deadline);

late MobileBrowserTestServer _server;
final GlobalKey<NavigatorState> _navKey = GlobalKey<NavigatorState>();

/// The hosts the offline content rule list lets through: only this test's
/// loopback server.
const Set<String> _loopback = <String>{'127.0.0.1'};

InAppWebViewBrowserPort _port({bool allowInteraction = false}) =>
    InAppWebViewBrowserPort(
      config: InAppWebViewBrowserConfig(
        allowInteraction: allowInteraction,
        navigatorKey: _navKey,
        offlineAllowedHosts: _loopback,
        onLog: print,
      ),
    );

/// The contract harness. [interactive] lets sessions present the visible
/// interaction sheet (protocol 1.3 completion cases); the simulated user
/// dismisses it through the same handler as the sheet's swipe-down.
final class _WkHarness implements InteractiveBrowserPortHarness {
  _WkHarness({this.interactive = false});

  final bool interactive;
  InAppWebViewBrowserPort? _current;

  @override
  Future<BrowserPort> start() async {
    _server.hold();
    return _current = _port(allowInteraction: interactive);
  }

  @override
  Future<void> closeInteractionWindow() async {
    final watch = Stopwatch()..start();
    while (watch.elapsed < const Duration(seconds: 10)) {
      for (final InAppWebViewBrowserSession s
          in _current?.sessions ?? const <InAppWebViewBrowserSession>{}) {
        if (s.isShowingInteraction) {
          // Let the sheet finish presenting, as a user would.
          await Future<void>.delayed(const Duration(milliseconds: 300));
          await s.debugUserDismiss();
          return;
        }
      }
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    throw StateError('no interaction sheet was shown');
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
  bool get canShowInteraction => interactive;

  @override
  String heldScript(String resultJson) =>
      'fetch("/held").then(function (r) { return r.text(); }).then(function () { return $resultJson; })';

  @override
  Future<void> releaseHeld() async => _server.release();

  @override
  Uri get crossOriginFramePageUrl => _server.url('/framed');

  @override
  String crossOriginFramePostScript(String name, String message) => '''
crossOriginFramePost(${jsonEncode(name)}, ${jsonEncode(message)})''';
}

SourceIdentity _source(String id, {String ecosystem = 'paperback'}) =>
    mobileBrowserSource('u10', id, ecosystem: ecosystem);

Future<InAppWebViewBrowserSession> _open(
  InAppWebViewBrowserPort port,
  String id, {
  int generation = 1,
  String? ua,
}) async {
  final BrowserOutcome<BrowserSession> opened = await port.openSession(
    BrowserSessionRequest(
      source: _source(id),
      generation: generation,
      userAgent: ua,
    ),
  );
  expect(opened, isA<BrowserCompleted<BrowserSession>>());
  return opened.valueOrNull! as InAppWebViewBrowserSession;
}

Future<void> _waitUntil(
  bool Function() condition,
  String what, {
  Duration bound = const Duration(seconds: 10),
}) => waitUntil(
  condition,
  what,
  bound: bound,
  poll: const Duration(milliseconds: 10),
);

void main() {
  final IntegrationTestWidgetsFlutterBinding binding =
      IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  setUpAll(() async {
    // ignore: missing_provider_scope
    runApp(MaterialApp(navigatorKey: _navKey, home: const SizedBox.shrink()));
    _server = await MobileBrowserTestServer.start();
  });

  tearDownAll(() async {
    await _server.close();
  });

  group('QuickJS on iOS', () {
    test('the vendored QuickJS-ng library loads and evaluates on the root and a worker isolate', () async {
      await verifyQuickJsRootAndWorker();
    });
  });

  group('Paperback in an in-app worker isolate (AE4, AE7)', () {
    setUpAll(() {
      if (_repoRoot.isEmpty) {
        fail(
          'Pass --dart-define=SRT_REPO_ROOT=<repository root> (host path, Simulator)',
        );
      }
      Directory.current = _repoRoot;
    });

    registerPaperbackIsolateCoreCases(
      siteLimits: _limits,
    );

    test('AE11: MangaFire 0.9 executeInWebView runs on WKWebView (offline replay; outcome recorded)', () async {
      final port = InAppWebViewBrowserPort(
        config: const InAppWebViewBrowserConfig(
          allowInteraction: false,
          offlineAllowedHosts: <String>{},
          onLog: print,
        ),
      );
      try {
        final InAppSiteRun run = await runSiteInIsolate(
          'mangafire',
          limits: _limits(deadline: const Duration(minutes: 2)),
          port: port,
        );
        final BundleRun r = run.runs.single;
        expect(run.misses, isEmpty);
        // A named failure, never an empty success; every session closed.
        expect(r.page1, isA<SourceFailed<SearchPage>>());
        expect(port.sessions, isEmpty);
      } finally {
        await port.dispose();
      }
    }, timeout: const Timeout(Duration(minutes: 10)));
  });

  group('WKWebView BrowserPort', () {
    group('contract', () {
      runBrowserPortContractSuite('WKWebView (iOS)', _WkHarness.new);
      // Protocol 1.3 interaction completion with a presented sheet: page
      // signal, user dismissal, timeout and cancel, session close.
      runBrowserPortContractSuite(
        'WKWebView (iOS, interactive)',
        () => _WkHarness(interactive: true),
      );
    });

    test('AE8: creation on the platform thread, completion with status, and navigation failure', () async {
      final InAppWebViewBrowserPort port = _port();
      try {
        expect(ui.isRunningOnPlatformThread, isTrue);
        final InAppWebViewBrowserSession s = await _open(port, 'a');
        final BrowserOutcome<BrowserPage> ok = await s.loadUrl(
          _server.url('/page'),
        );
        expect(ok.valueOrNull?.statusCode, 200);
        final BrowserOutcome<BrowserPage> missing = await s.loadUrl(
          _server.url('/missing'),
        );
        expect(missing.valueOrNull?.statusCode, 404);
        final Uri gone = await _server.closedPortUrl();
        final BrowserOutcome<BrowserPage> failed = await s.loadUrl(gone);
        expect(failed, isA<BrowserNavigationFailed<BrowserPage>>());
        // Offline rule list: a non-loopback host is blocked, never fetched.
        final BrowserOutcome<BrowserPage> blocked = await s.loadUrl(
          Uri.parse('https://example.com/'),
        );
        expect(blocked, isA<BrowserNavigationFailed<BrowserPage>>());
        expect(s.pendingOperations, 0);
        expect(await s.close(), isA<BrowserCompleted<void>>());
      } finally {
        await port.dispose();
      }
    });

    test('the cross-origin child frame runs and acknowledges, so the origin-rule drop is real', () async {
      final InAppWebViewBrowserPort port = _port();
      try {
        final InAppWebViewBrowserSession s = await _open(port, 'a');
        // Registered before the load, so the child frame has the channel
        // object too and really calls it.
        final messages = <String>[];
        await s.setMessageHandler('bridge', messages.add);
        expect(
          await s.loadUrl(_server.url('/framed')),
          isA<BrowserCompleted<BrowserPage>>(),
        );
        final BrowserOutcome<String> posted = await s.evaluate(
          _WkHarness().crossOriginFramePostScript(
            'bridge',
            'from-cross-origin-frame',
          ),
        );
        await s.evaluate(
          BrowserMessageChannel.postScript('bridge', 'same-origin'),
        );
        await _waitUntil(
          () => messages.contains('same-origin'),
          'the same-origin marker',
        );
        expect(posted.valueOrNull, 'true');
        expect(messages, <String>['same-origin']);
        await s.close();
      } finally {
        await port.dispose();
      }
    });

    test('AE8: a visible interaction completes on user dismissal, or times out, and settles once', () async {
      final InAppWebViewBrowserPort port = _port(allowInteraction: true);
      try {
        final InAppWebViewBrowserSession s = await _open(port, 'a');
        expect(
          await s.loadUrl(_server.url('/page')),
          isA<BrowserCompleted<BrowserPage>>(),
        );
        final Future<BrowserOutcome<void>> shown = s.showForInteraction(
          timeout: const Duration(seconds: 30),
        );
        await _waitUntil(() => s.isShowingInteraction, 'the sheet to present');
        await Future<void>.delayed(
          const Duration(seconds: 2),
        ); // visible on the device for the record
        await s.debugUserDismiss();
        final BrowserOutcome<void> first = await shown;
        expect(first, isA<BrowserCompleted<void>>());
        await s.debugUserDismiss(); // a late second dismissal changes nothing
        expect(await shown, same(first));

        final BrowserOutcome<void> timedOut = await s.showForInteraction(
          timeout: const Duration(seconds: 1),
        );
        expect(timedOut, isA<BrowserInteractionRequired<void>>());
        expect(s.isShowingInteraction, isFalse);

        final cancel = CancellationSource();
        final Future<BrowserOutcome<void>> cancelled = s.showForInteraction(
          timeout: const Duration(seconds: 30),
          cancel: cancel.token,
        );
        await _waitUntil(
          () => s.isShowingInteraction,
          'the sheet to present again',
        );
        cancel.cancel('operation deadline');
        expect(await cancelled, isA<BrowserCancelled<void>>());
        await s.close();
      } finally {
        await port.dispose();
      }
    });

    test('AE8: backgrounding cancels pending work once, refuses new work, and resumes in the foreground', () async {
      final InAppWebViewBrowserPort port = _port();
      try {
        final InAppWebViewBrowserSession s = await _open(port, 'a');
        expect(
          await s.loadUrl(_server.url('/page')),
          isA<BrowserCompleted<BrowserPage>>(),
        );
        _server.hold();
        final Future<BrowserOutcome<String>> held = s.evaluate(
          _WkHarness().heldScript('"late"'),
        );
        await Future<void>.delayed(const Duration(milliseconds: 200));
        port.setBackgrounded(true);
        expect(await held, isA<BrowserCancelled<String>>());
        expect(
          await s.loadUrl(_server.url('/page')),
          isA<BrowserCancelled<BrowserPage>>(),
        );
        expect(await s.evaluate('1'), isA<BrowserCancelled<String>>());
        // The held fetch completes now; its late callback is discarded.
        _server.release();
        await Future<void>.delayed(const Duration(milliseconds: 300));
        expect(await held, isA<BrowserCancelled<String>>());
        port.setBackgrounded(false);
        expect(
          await s.loadUrl(_server.url('/page')),
          isA<BrowserCompleted<BrowserPage>>(),
        );
        expect((await s.evaluate('1 + 1')).valueOrNull, '2');
        expect(s.pendingOperations, 0);
        await s.close();
      } finally {
        await port.dispose();
      }
    });

    test('AE8: late callbacks after supersession, close and fencing settle the right operation once', () async {
      final InAppWebViewBrowserPort port = _port();
      try {
        final InAppWebViewBrowserSession s = await _open(port, 'a');
        final Future<BrowserOutcome<BrowserPage>> first = s.loadUrl(
          _server.url('/page'),
        );
        final Future<BrowserOutcome<BrowserPage>> second = s.loadUrl(
          _server.url('/utf8'),
        );
        expect(await first, isA<BrowserCancelled<BrowserPage>>());
        expect((await second).valueOrNull?.finalUrl, _server.url('/utf8'));

        _server.hold();
        final Future<BrowserOutcome<String>> pendingEval = s.evaluate(
          _WkHarness().heldScript('1'),
        );
        final Future<BrowserOutcome<BrowserPage>> pendingLoad = s.loadUrl(
          _server.url('/page'),
        );
        final messages = <String>[];
        await s.setMessageHandler('bridge', messages.add);
        final BrowserOutcome<void> closed = await s.close();
        expect(closed, isA<BrowserCompleted<void>>());
        expect(await pendingEval, isA<BrowserCancelled<String>>());
        expect(await pendingLoad, isA<BrowserCancelled<BrowserPage>>());
        _server.release();
        await Future<void>.delayed(const Duration(milliseconds: 500));
        expect(messages, isEmpty);
        expect(s.pendingOperations, 0);
        expect(await s.evaluate('1'), isA<BrowserCancelled<String>>());

        final InAppWebViewBrowserSession old = await _open(port, 'b');
        await port.fence(2);
        expect(old.isClosed, isTrue);
        expect(
          await old.loadUrl(_server.url('/page')),
          isA<BrowserCancelled<BrowserPage>>(),
        );
      } finally {
        await port.dispose();
      }
    });

    test('cookies, user agent, language, binary and UTF-8 stay consistent and per source', () async {
      final InAppWebViewBrowserPort port = _port();
      try {
        final InAppWebViewBrowserSession a = await _open(
          port,
          'a',
          ua: paperbackDefaultUserAgent,
        );
        final InAppWebViewBrowserSession b = await _open(port, 'b');
        await verifyMobileBrowserConsistency(
          server: _server,
          a: a,
          b: b,
          updatedUserAgent: 'U10-UA/1.0',
          checkLoadDataUtf8: true,
        );
        await a.close();
        await b.close();
      } finally {
        await port.dispose();
      }
    });

    test("Tachi android.webkit translation: the shim's reverse requests through the bridge on WKWebView", () async {
      final InAppWebViewBrowserPort port = _port();
      final SourceIdentity tachi = _source('mangafire', ecosystem: 'tachi');
      final events = <(String, Uint8List)>[];
      final bridge =
          BrowserReverseBridge(
              port: port,
              interactionTimeout: const Duration(seconds: 5),
              resolveSource: (String? packageId, String sourceId) =>
                  packageId == tachi.packageId && sourceId == tachi.sourceId
                  ? tachi
                  : null,
              onLog: print,
            )
            ..emitEvent = (
              String op,
              Uint8List payload, {
              required int generation,
            }) => events.add((op, payload));
      Future<SourceOutcome<Uint8List>> send(
        String op,
        Uint8List payload,
      ) => bridge.handle(
        ReverseRequest(
          op: op,
          payload: payload,
          packageId: tachi.packageId,
          generation: 1,
          cancel: CancellationToken.none,
        ),
      );
      Uint8List ok(SourceOutcome<Uint8List> o) =>
          (o as SourceSuccess<Uint8List>).value;
      try {
        final String session = HostBrowserOpenResponse.fromBuffer(
          ok(
            await send(
              'host.browser.open',
              HostBrowserOpenRequest(
                sourceId: tachi.sourceId,
                userAgent: 'Mozilla/5.0 (Linux; Android 14)',
              ).writeToBuffer(),
            ),
          ),
        ).session;
        // MangaFire's fallback path: addJavascriptInterface(obj, "ipc"),
        // loadDataWithBaseURL, then evaluateJavascript.
        ok(
          await send(
            'host.browser.setMessageHandler',
            HostBrowserSetMessageHandlerRequest(
              session: session,
              name: 'ipc',
              enabled: true,
            ).writeToBuffer(),
          ),
        );
        ok(
          await send(
            'host.browser.loadData',
            HostBrowserLoadDataRequest(
              session: session,
              html: '<html><body><script>window.ipc.postMessage("solved")</script></body></html>',
              baseUrl: 'https://mangafire.to/',
            ).writeToBuffer(),
          ),
        );
        final evaluated = HostBrowserEvaluateResponse.fromBuffer(
          ok(
            await send(
              'host.browser.evaluate',
              HostBrowserEvaluateRequest(
                session: session,
                script: 'throw new Error("probe")',
              ).writeToBuffer(),
            ),
          ),
        );
        // The shim ignores scriptError: Android semantics (result "null").
        expect(evaluated.result, 'null');
        expect(evaluated.scriptError, contains('probe'));
        await _waitUntil(
          () => events.any((e) => e.$1 == BrowserReverseBridge.messageOp),
          'ipc messages',
        );
        final messages = <String>[
          for (final (String op, Uint8List p) in events)
            if (op == BrowserReverseBridge.messageOp)
              HostBrowserMessageEvent.fromBuffer(p).message,
        ];
        expect(messages, <String>['solved']);
        ok(
          await send(
            'host.browser.close',
            HostBrowserSessionRequest(session: session).writeToBuffer(),
          ),
        );
      } finally {
        await bridge.close();
        await port.dispose();
      }
    });
  });
}
