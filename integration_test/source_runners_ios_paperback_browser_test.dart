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
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:paperback_plugin_loader/paperback_plugin_loader.dart';
import 'package:source_runtime/source_runtime.dart';
import 'package:source_runtime_ios/source_runtime_ios.dart';
import 'package:source_runtime_testing/source_runtime_testing.dart';

import '../packages/paperback_plugin_loader/test/support/in_app_support.dart';
import '../packages/paperback_plugin_loader/test/support/paperback_scenarios.dart';
import 'support/mobile_browser_server.dart';
import 'support/paperback_device_cases.dart';

const String _repoRoot = String.fromEnvironment('SRT_REPO_ROOT');
const bool _manual = bool.fromEnvironment('SRT_MANUAL');

final Map<String, Object?> _report = <String, Object?>{
  'unit': 'U10',
  'evidence': Platform.resolvedExecutable.contains('/CoreSimulator/')
      ? 'simulator'
      : 'physical-device',
  'os': Platform.operatingSystemVersion,
  'dart': Platform.version,
  'locale': Platform.localeName,
};

void _record(String key, Object? value) {
  _report[key] = value;
  print('SRT_U10 $key ${jsonEncode(value)}');
}

const SupervisorLimits _supervisorLimits = SupervisorLimits(
  maxConcurrentPackages: 1,
  operationDeadline: Duration(minutes: 15),
  cancelGrace: Duration(seconds: 5),
  interactionTimeout: Duration(seconds: 5),
  shutdownGrace: Duration(seconds: 5),
);

PaperbackRuntimeLimits _limits({
  Duration deadline = const Duration(minutes: 15),
}) => paperbackLoopLimits(deadline);

late MobileBrowserTestServer _server;

/// The hosts the offline content rule list lets through: only this test's
/// loopback server.
const Set<String> _loopback = <String>{'127.0.0.1'};

WKWebViewBrowserPort _port({bool allowInteraction = false}) =>
    WKWebViewBrowserPort(
      config: WKWebViewBrowserConfig(
        allowInteraction: allowInteraction,
        offlineAllowedHosts: _loopback,
        storageDeletionTimeout: const Duration(seconds: 10),
        onLog: print,
      ),
    );

/// The contract harness. [interactive] lets sessions present the visible
/// interaction sheet (protocol 1.3 completion cases); the simulated user
/// dismisses it through the same handler as the sheet's swipe-down.
final class _WkHarness implements InteractiveBrowserPortHarness {
  _WkHarness({this.interactive = false});

  final bool interactive;
  WKWebViewBrowserPort? _current;

  @override
  Future<BrowserPort> start() async {
    _server.hold();
    return _current = _port(allowInteraction: interactive);
  }

  @override
  Future<void> closeInteractionWindow() async {
    final watch = Stopwatch()..start();
    while (watch.elapsed < const Duration(seconds: 10)) {
      for (final WKWebViewBrowserSession s
          in _current?.sessions ?? const <WKWebViewBrowserSession>{}) {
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

  @override
  Uri get sameOriginFramePageUrl => _server.url('/same-framed');

  @override
  Uri get sameOriginFrameUrl => _server.url('/frame');

  @override
  Uri get echoUrl => _server.url('/echo');
}

SourceIdentity _source(String id, {String ecosystem = 'paperback'}) =>
    mobileBrowserSource('u10', id, ecosystem: ecosystem);

Future<WKWebViewBrowserSession> _open(
  WKWebViewBrowserPort port,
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
  return opened.valueOrNull! as WKWebViewBrowserSession;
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

  setUpAll(() async {
    _server = await MobileBrowserTestServer.start();
    _record('platformThread', ui.isRunningOnPlatformThread);
    _record(
      'wkwebviewUnavailableReason',
      WKWebViewBrowserPort.unavailableReason,
    );
    _record('capabilities', wkWebViewCapabilities.toJson());
  });

  tearDownAll(() async {
    await _server.close();
    binding.reportData = _report;
    print('SRT_U10_REPORT ${jsonEncode(_report)}');
  });

  group('QuickJS on iOS', () {
    test('the vendored QuickJS-ng library loads and evaluates on the root and a worker isolate', () async {
      _record('quickjsSmoke', await verifyQuickJsRootAndWorker());
    });

    test(
      'KTD25: limits derived on this device from a worker isolate measurement',
      () async {
        final PaperbackWorkerPlan plan = await planPaperbackIsolateWorker();
        _record('sizing', <String, Object?>{
          ...plan.sizing.toJson(),
          'deadlineHeadroomMicros': plan.deadlineHeadroom.inMicroseconds,
          'cancelGraceMicros': plan.cancelGrace.inMicroseconds,
        });
        expect(
          plan.sizing.limits.maxStackBytes,
          lessThan(plan.sizing.device.threadStackBytes ?? 1 << 40),
        );
      },
      timeout: const Timeout(Duration(minutes: 5)),
    );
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
      deadlineHeadroom: () => null,
      supervisorLimits: _supervisorLimits,
      record: _record,
    );

    test('AE11: MangaFire 0.9 executeInWebView runs on WKWebView (offline replay; outcome recorded)', () async {
      final port = WKWebViewBrowserPort(
        config: const WKWebViewBrowserConfig(
          allowInteraction: false,
          // Block every network load: the page's own scripts would reach
          // mangafire.to, and tests never contact a server.
          offlineAllowedHosts: <String>{},
          storageDeletionTimeout: Duration(seconds: 10),
          onLog: print,
        ),
      );
      try {
        final InAppSiteRun run = await runSiteInIsolate(
          'mangafire',
          limits: _limits(deadline: const Duration(minutes: 2)),
          supervisorLimits: _supervisorLimits,
          port: port,
        );
        final BundleRun r = run.runs.single;
        _record('mangafire', <String, Object?>{
          ...r.toJson(),
          'served': run.served,
          'browserLog': <String>[
            for (final String l in run.log)
              if (l.contains('wkwebview') || l.contains('browser')) l,
          ],
          'sessionsLeftOpen': port.sessions.length,
        });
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
      final WKWebViewBrowserPort port = _port();
      try {
        expect(ui.isRunningOnPlatformThread, isTrue);
        final WKWebViewBrowserSession s = await _open(port, 'a');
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
        _record('ae8-navigation', <String, Object?>{
          'missing': '${missing.valueOrNull?.statusCode}',
          'closedPort': '$failed',
          'offlineBlocked': '$blocked',
        });
        expect(s.pendingOperations, 0);
        expect(await s.close(), isA<BrowserCompleted<void>>());
      } finally {
        await port.dispose();
      }
    });

    test('the cross-origin child frame runs and acknowledges, so the origin-rule drop is real', () async {
      final WKWebViewBrowserPort port = _port();
      try {
        final WKWebViewBrowserSession s = await _open(port, 'a');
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
        _record('cross-origin-frame', <String, Object?>{
          'acknowledged': '$posted',
          'delivered': messages,
        });
        expect(posted.valueOrNull, 'true');
        expect(messages, <String>['same-origin']);
        await s.close();
      } finally {
        await port.dispose();
      }
    });

    test('AE8: a visible interaction completes on user dismissal, or times out, and settles once', () async {
      final WKWebViewBrowserPort port = _port(allowInteraction: true);
      try {
        final WKWebViewBrowserSession s = await _open(port, 'a');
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
        _record('ae8-interaction', <String, Object?>{
          'dismissed': '$first',
          'timeout': '$timedOut',
        });
        await s.close();
      } finally {
        await port.dispose();
      }
    });

    test(
      'AE8 (manual): a real swipe-down of the presented sheet completes the interaction',
      () async {
        final WKWebViewBrowserPort port = _port(allowInteraction: true);
        try {
          final WKWebViewBrowserSession s = await _open(port, 'a');
          expect(
            await s.loadUrl(_server.url('/utf8')),
            isA<BrowserCompleted<BrowserPage>>(),
          );
          final Future<BrowserOutcome<void>> shown = s.showForInteraction(
            timeout: const Duration(seconds: 120),
          );
          await _waitUntil(
            () => s.isShowingInteraction,
            'the sheet to present',
          );
          _record('manual-sheet', 'presented');
          final BrowserOutcome<void> outcome = await shown;
          _record('manual-sheet-outcome', '$outcome');
          expect(outcome, isA<BrowserCompleted<void>>());
          await s.close();
        } finally {
          await port.dispose();
        }
      },
      skip: _manual ? false : 'Needs a person or device automation to swipe the sheet (--dart-define=SRT_MANUAL=true)',
      timeout: const Timeout(Duration(minutes: 3)),
    );

    test(
      'AE8 (manual): real app backgrounding through the Flutter lifecycle',
      () async {
        final WKWebViewBrowserPort port = _port()..bindToAppLifecycle();
        try {
          final WKWebViewBrowserSession s = await _open(port, 'a');
          expect(
            await s.loadUrl(_server.url('/page')),
            isA<BrowserCompleted<BrowserPage>>(),
          );
          _server.hold();
          final Future<BrowserOutcome<String>> held = s.evaluate(
            _WkHarness().heldScript('"late"'),
          );
          _record('manual-background', 'waiting');
          await _waitUntil(
            () => port.isBackgrounded,
            'the app to enter the background',
            bound: const Duration(seconds: 90),
          );
          final BrowserOutcome<String> cancelled = await held;
          await _waitUntil(
            () => !port.isBackgrounded,
            'the app to return',
            bound: const Duration(seconds: 90),
          );
          _server.release();
          final BrowserOutcome<BrowserPage> resumed = await s.loadUrl(
            _server.url('/page'),
          );
          _record('manual-background-outcome', <String, String>{
            'pending': '$cancelled',
            'afterForeground': '$resumed',
          });
          expect(cancelled, isA<BrowserCancelled<String>>());
          expect(resumed, isA<BrowserCompleted<BrowserPage>>());
          await s.close();
        } finally {
          await port.dispose();
        }
      },
      skip: _manual ? false : 'Needs device automation to background the app (--dart-define=SRT_MANUAL=true)',
      timeout: const Timeout(Duration(minutes: 4)),
    );

    test('AE8: backgrounding cancels pending work once, refuses new work, and resumes in the foreground', () async {
      final WKWebViewBrowserPort port = _port();
      try {
        final WKWebViewBrowserSession s = await _open(port, 'a');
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
      final WKWebViewBrowserPort port = _port();
      try {
        final WKWebViewBrowserSession s = await _open(port, 'a');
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

        final WKWebViewBrowserSession old = await _open(port, 'b');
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
      final WKWebViewBrowserPort port = _port();
      try {
        final WKWebViewBrowserSession a = await _open(
          port,
          'a',
          ua: paperbackDefaultUserAgent,
        );
        final WKWebViewBrowserSession b = await _open(port, 'b');
        final Map<String, Object?> data = await verifyMobileBrowserConsistency(
          server: _server,
          a: a,
          b: b,
          updatedUserAgent: 'U10-UA/1.0',
          checkInitialUserAgent: a.debugUserAgent,
          checkLoadDataUtf8: true,
        );
        _record('consistency', data);
        await a.close();
        await b.close();
      } finally {
        await port.dispose();
      }
    });

    test("Tachi android.webkit translation: the shim's reverse requests through the bridge on WKWebView", () async {
      final WKWebViewBrowserPort port = _port();
      final SourceIdentity tachi = _source('mangafire', ecosystem: 'tachi');
      final events = <(String, Map<String, Object?>)>[];
      final bridge =
          BrowserReverseBridge(
              port: port,
              interactionTimeout: const Duration(seconds: 5),
              resolveSource: (String? packageId, String sourceId) =>
                  packageId == tachi.packageId && sourceId == tachi.sourceId
                  ? tachi
                  : null,
              replacementTimeout: const Duration(seconds: 5),
              onLog: print,
            )
            ..emitEvent = (
              String op,
              Map<String, Object?> payload, {
              required int generation,
            }) => events.add((op, payload));
      Future<SourceOutcome<Map<String, Object?>>> send(
        HostBrowserRequest<ProtocolPayload> r,
      ) => bridge.handle(
        ReverseRequest(
          op: r.operation.wire,
          payload: r.toJson(),
          packageId: tachi.packageId,
          generation: 1,
          cancel: CancellationToken.none,
          protocolMinor: 2,
        ),
      );
      Map<String, Object?> ok(SourceOutcome<Map<String, Object?>> o) =>
          (o as SourceSuccess<Map<String, Object?>>).value;
      try {
        final opened = HostBrowserOpened.fromJson(
          ok(
            await send(
              HostBrowserOpen(
                sourceId: tachi.sourceId,
                userAgent: 'Mozilla/5.0 (Linux; Android 14)',
              ),
            ),
          ),
        );
        final String session = opened.session;
        expect(opened.capabilities, wkWebViewCapabilities);
        // MangaFire's fallback path: addJavascriptInterface(obj, "ipc"),
        // a page-start script, loadDataWithBaseURL, then evaluateJavascript.
        ok(
          await send(
            HostBrowserSetMessageHandler(
              session: session,
              name: 'ipc',
              enabled: true,
            ),
          ),
        );
        ok(
          await send(
            HostBrowserAddPageStartScript(
              session: session,
              script: 'window.ipc.postMessage("start:" + location.href)',
            ),
          ),
        );
        ok(
          await send(
            HostBrowserSetRequestInterception(
              session: session,
              mode: HostBrowserInterception.observe,
            ),
          ),
        );
        final SourceOutcome<Map<String, Object?>> replace = await send(
          HostBrowserSetRequestInterception(
            session: session,
            mode: HostBrowserInterception.replace,
          ),
        );
        expect(
          (replace as SourceFailed<Map<String, Object?>>).failure,
          isA<CapabilityUnavailableFailure>().having(
            (CapabilityUnavailableFailure f) => f.message,
            'message',
            contains('replaceRequests'),
          ),
        );
        ok(
          await send(
            HostBrowserLoadData(
              session: session,
              html: '<html><body><script>window.ipc.postMessage("solved")</script></body></html>',
              baseUrl: Uri.parse('https://mangafire.to/'),
            ),
          ),
        );
        final evaluated = HostBrowserEvaluated.fromJson(
          ok(
            await send(
              HostBrowserEvaluate(
                session: session,
                script: 'throw new Error("probe")',
              ),
            ),
          ),
        );
        // The shim ignores scriptError: Android semantics (result "null").
        expect(evaluated.result, 'null');
        expect(evaluated.scriptError, contains('probe'));
        await _waitUntil(
          () => events.where((e) => e.$1 == HostBrowserMessage.op).length >= 2,
          'ipc messages',
        );
        final messages = <String>[
          for (final (String op, Map<String, Object?> p) in events)
            if (op == HostBrowserMessage.op)
              HostBrowserMessage.fromJson(p).message,
        ];
        expect(
          messages,
          containsAll(<String>['start:https://mangafire.to/', 'solved']),
        );
        ok(await send(HostBrowserClose(session: session)));
        _record('tachi-translation', <String, Object?>{
          'messages': messages,
          'scriptError': evaluated.scriptError,
        });
      } finally {
        await bridge.close();
        await port.dispose();
      }
    });
  });
}
