// U12 device cases, registered from source_runners_android_test.dart:
// Paperback in an app-owned worker isolate on the vendored QuickJS-ng, and
// the app-process Android WebView BrowserPort (KTD19, KTD20, KTD23, KTD25).
//
// No case contacts a server. Paperback HTTP replays the committed captures
// (fixtures/source_captures/paperback/, delivered through the plugin's
// debug-only asset folder); every BrowserPort in these cases runs in replay
// mode: the process's WebViews go through a loopback proxy that refuses
// every request with no DIRECT fallback, so only the loopback server this
// file starts answers. Each case prints one `U12_RECEIPT {json}` line.
//
// Evidence from an emulator is labelled `emulator`; it never stands in for
// the physical ARM64 cells.

// ignore_for_file: avoid_print, do_not_use_environment

import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:paperback_plugin_loader/paperback_plugin_loader.dart';
import 'package:source_runtime/source_runtime.dart';
import 'package:source_runtime_android/source_runtime_android.dart';
import 'package:source_runtime_testing/source_runtime_testing.dart';

import '../packages/paperback_plugin_loader/test/support/in_app_support.dart';
import '../packages/paperback_plugin_loader/test/support/paperback_scenarios.dart';
import 'support/mobile_browser_server.dart';
import 'support/paperback_device_cases.dart';

void _receipt(String scenario, Map<String, Object?> data) {
  print(
    'U12_RECEIPT ${jsonEncode(<String, Object?>{'scenario': scenario, 'evidence': _evidence, 'abi': '${Abi.current()}', ...data})}',
  );
}

/// `emulator` on an Android emulator image, else `physical-device`.
final String _evidence = () {
  try {
    final String hw = File('/proc/cpuinfo').readAsStringSync();
    final bool emulated =
        Abi.current() == Abi.androidX64 ||
        hw.contains('QEMU') ||
        hw.contains('Android virtual');
    return emulated ? 'emulator' : 'physical-device';
  } on Object {
    return 'unknown';
  }
}();

const SupervisorLimits _supervisorLimits = SupervisorLimits(
  maxConcurrentPackages: 1,
  operationDeadline: Duration(minutes: 15),
  cancelGrace: Duration(seconds: 5),
  interactionTimeout: Duration(seconds: 30),
  shutdownGrace: Duration(seconds: 5),
);

late MobileBrowserTestServer _server;

Future<AndroidWebViewBrowserPort> _startPort({
  bool allowInteraction = false,
  bool disableProfiles = false,
  List<String>? log,
}) async {
  final SourceOutcome<AndroidWebViewBrowserPort> started =
      await AndroidWebViewBrowserPort.start(
        config: AndroidBrowserConfig(
          allowInteraction: allowInteraction,
          offline: true,
          disableProfiles: disableProfiles,
          onLog: (String l) {
            log?.add(l);
            print(l);
          },
        ),
      );
  if (started case SourceFailed<AndroidWebViewBrowserPort>(
    :final SourceFailure failure,
  )) {
    fail('Browser port did not start: ${failure.code}: ${failure.message}');
  }
  return started.valueOrNull!;
}

final class _AndroidHarness implements InteractiveBrowserPortHarness {
  AndroidWebViewBrowserPort? _current;

  @override
  Future<BrowserPort> start() async {
    _server.hold();
    return _current = await _startPort(allowInteraction: true);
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
  bool get canShowInteraction => true;

  @override
  Future<void> closeInteractionWindow() async {
    final AndroidWebViewBrowserPort port = _current!;
    await _waitUntil(
      () async => (await port.debugState())['interactionActivity'] != null,
      'the interaction Activity to show',
    );
    if (!await port.debugCloseInteractionAsUser()) {
      fail('No interaction Activity to close');
    }
  }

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

  @override
  Uri get sameOriginFramePageUrl => _server.url('/same-framed');

  @override
  Uri get sameOriginFrameUrl => _server.url('/frame');

  @override
  Uri get echoUrl => _server.url('/echo');
}

SourceIdentity _source(String id) => mobileBrowserSource('u12', id);

Future<AndroidWebViewBrowserSession> _open(
  AndroidWebViewBrowserPort port,
  String id, {
  String? ua,
}) async {
  final BrowserOutcome<BrowserSession> opened = await port.openSession(
    BrowserSessionRequest(source: _source(id), generation: 1, userAgent: ua),
  );
  expect(opened, isA<BrowserCompleted<BrowserSession>>());
  return opened.valueOrNull! as AndroidWebViewBrowserSession;
}

Future<void> _waitUntil(
  FutureOr<bool> Function() condition,
  String what, {
  Duration bound = const Duration(seconds: 15),
}) => waitUntil(condition, what, bound: bound);

PaperbackBrowser _paperbackBrowser(
  InProcessBrowserChannel channel,
  String sourceId,
) => PaperbackBrowser(
  channel,
  sourceId: sourceId,
  resultTimeout: const Duration(seconds: 30),
);

InProcessBrowserChannel _channel(
  AndroidWebViewBrowserPort port,
  SourceIdentity source, {
  List<String>? log,
}) => InProcessBrowserChannel(
  port: port,
  source: source,
  interactionTimeout: const Duration(seconds: 30),
  onLog: (String l) => log?.add(l),
);

/// Registers the U12 cases. The Paperback group copies the fixtures from the
/// plugin's debug asset folder into the app cache first.
void registerU12Cases() {
  group('U12 Paperback in an app worker isolate', () {
    late Directory previous;
    late PaperbackWorkerPlan plan;

    setUpAll(() async {
      previous = Directory.current;
      final String copied = copyFixtureAssetDirectory(
        'source_captures/paperback',
      );
      copyFixtureAssetDirectory('source_captures/_shared_bodies');
      // <cache>/fixtures/source_captures/paperback → <cache>
      Directory.current = Directory(copied).parent.parent.parent;
      expect(paperbackFixtures().existsSync(), isTrue);
      plan = await planPaperbackIsolateWorker();
    });

    tearDownAll(() => Directory.current = previous);

    test('QuickJS-ng: the vendored build for this ABI loads and evaluates on the root and a worker isolate', () async {
      final Map<String, Object?> info = await verifyQuickJsRootAndWorker();
      expect(
        AndroidPaperbackBackend.register(_FakeProvider('paperback')),
        isA<SourceSuccess<AndroidPaperbackBackend>>(),
      );
      expect(
        AndroidPaperbackBackend.register(_FakeProvider('tachi')),
        isA<SourceFailed<AndroidPaperbackBackend>>(),
      );
      _receipt('quickjs', <String, Object?>{
        'nativeLibrary': paperbackNativeLibrary,
        ...info,
      });
    });

    test(
      'KTD25: limits derived on this device from a worker isolate measurement',
      () async {
        _receipt('sizing', <String, Object?>{
          ...plan.sizing.toJson(),
          'deadlineHeadroomMicros': plan.deadlineHeadroom.inMicroseconds,
          'cancelGraceMicros': plan.cancelGrace.inMicroseconds,
          'handshakeDeadlineMicros': plan.handshakeDeadline.inMicroseconds,
        });
        expect(
          plan.sizing.limits.maxStackBytes,
          lessThan(plan.sizing.device.threadStackBytes ?? 1 << 40),
        );
      },
    );

    registerPaperbackIsolateCoreCases(
      siteLimits: () => plan.sizing.limits,
      deadlineHeadroom: () => plan.deadlineHeadroom,
      supervisorLimits: _supervisorLimits,
      record: _receipt,
      includeMangahub: true,
      includeMemoryExhaustion: true,
    );

    test('AE11: MangaFire 0.9 executeInWebView runs on the app-process WebView (offline replay; outcome recorded)', () async {
      final log = <String>[];
      final AndroidWebViewBrowserPort port = await _startPort(log: log);
      try {
        final InAppSiteRun run = await runSiteInIsolate(
          'mangafire',
          limits: plan.sizing.limits,
          deadlineHeadroom: plan.deadlineHeadroom,
          supervisorLimits: _supervisorLimits,
          port: port,
        );
        final BundleRun r = run.runs.single;
        final Map<String, Object?> state = await port.debugState();
        _receipt('paperback-mangafire', <String, Object?>{
          ...r.toJson(),
          'served': run.served,
          'misses': run.misses,
          'browserLog': <String>[
            for (final String l in <String>[...run.log, ...log])
              if (l.contains('android-webview') || l.contains('browser')) l,
          ],
          'sessionsLeftOpen': port.sessions.length,
          'refusedBrowserRequests': state['refusedRequests'],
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

  group('U12 app-process BrowserPort', () {
    setUpAll(() async => _server = await MobileBrowserTestServer.start());
    tearDownAll(() => _server.close());

    group('contract', () {
      runBrowserPortContractSuite(
        'Android WebView (app process)',
        _AndroidHarness.new,
      );
    });

    test('isolation: profile per session where multi-profile exists; setProfile timing probed in both processes', () async {
      final AndroidWebViewBrowserPort port = await _startPort();
      try {
        final Map<String, Object?> app = await port.debugProbeProfiles();
        final gate = AndroidSourceRuntime();
        Map<String, Object?> service;
        try {
          await gate.bind().timeout(const Duration(seconds: 60));
          service = jsonDecode(
            await gate
                .call('profileProbe')
                .timeout(const Duration(seconds: 90)),
          ) as Map<String, Object?>;
        } finally {
          gate.dispose();
        }
        final AndroidWebViewBrowserSession a = await _open(port, 'a');
        final AndroidWebViewBrowserSession b = await _open(port, 'b');
        final Map<String, Object?> state = await port.debugState();
        _receipt('isolation-probe', <String, Object?>{
          'webView': port.info['webViewPackage'],
          'features': port.info['features'],
          'isolation': port.isolationReport,
          'sessionProfiles': <String?>[a.profile, b.profile],
          'profilesWhileOpen': state['profiles'],
          'appProcessSetProfile': app,
          'serviceProcessSetProfile': service,
        });
        if (port.sourceIsolationAvailable) {
          expect(a.profile, isNotNull);
          expect(a.profile, isNot(b.profile));
        }
        expect(await a.close(), isA<BrowserCompleted<void>>());
        expect(await b.close(), isA<BrowserCompleted<void>>());
        final Map<String, Object?> after = await port.debugState();
        // Each closed session's profile is deleted, or parked verified empty
        // for reuse while Chromium still holds it.
        final free = after['freeProfiles']! as List<Object?>;
        final leftover = <Object?>[
          for (final Object? p in after['profiles']! as List<Object?>)
            if ('$p'.startsWith('srt-') &&
                !'$p'.startsWith('srt-probe-') &&
                !free.contains(p))
              p,
        ];
        _receipt('isolation-close', <String, Object?>{
          'sessionProfiles': <String?>[a.profile, b.profile],
          'profilesAfterClose': after['profiles'],
          'freeProfiles': free,
          'leftover': leftover,
        });
        expect(leftover, isEmpty);
      } finally {
        await port.dispose();
      }
    }, timeout: const Timeout(Duration(minutes: 4)));

    test('isolation unavailable (no multi-profile): a second source is refused by name, never shares storage', () async {
      final AndroidWebViewBrowserPort port = await _startPort(
        disableProfiles: true,
      );
      try {
        expect(port.sourceIsolationAvailable, isFalse);
        final AndroidWebViewBrowserSession a = await _open(port, 'a');
        expect(a.profile, isNull);
        expect(
          await a.loadUrl(_server.url('/page')),
          isA<BrowserCompleted<BrowserPage>>(),
        );
        await a.setCookie(
          _server.url('/'),
          const BrowserCookie(name: 'shared', value: 'x'),
        );
        await a.evaluate('localStorage.setItem("k", "v")');
        final BrowserOutcome<BrowserSession> refused = await port.openSession(
          BrowserSessionRequest(source: _source('b'), generation: 1),
        );
        expect(
          refused,
          isA<BrowserCapabilityUnavailable<BrowserSession>>().having(
            (BrowserCapabilityUnavailable<BrowserSession> f) => f.reason,
            'reason',
            contains('isolation unavailable'),
          ),
        );
        expect(await a.close(), isA<BrowserCompleted<void>>());
        final AndroidWebViewBrowserSession b = await _open(port, 'b');
        expect(
          await b.loadUrl(_server.url('/page')),
          isA<BrowserCompleted<BrowserPage>>(),
        );
        expect((await b.getCookies(_server.url('/'))).valueOrNull, isEmpty);
        expect(
          (await b.evaluate('localStorage.getItem("k")')).valueOrNull,
          'null',
        );
        _receipt('isolation-unavailable', <String, Object?>{
          'isolation': port.isolationReport,
          'refused': '$refused',
        });
        await b.close();
      } finally {
        await port.dispose();
      }
    });

    test('replay mode fails closed: a non-loopback load and page fetch reach only the refusing proxy (no DNS)', () async {
      final AndroidWebViewBrowserPort port = await _startPort();
      try {
        final AndroidWebViewBrowserSession s = await _open(port, 'a');
        final BrowserOutcome<BrowserPage> blocked = await s.loadUrl(
          Uri.parse('https://example.com/'),
        );
        expect(blocked, isA<BrowserNavigationFailed<BrowserPage>>());
        expect(
          await s.loadUrl(_server.url('/page')),
          isA<BrowserCompleted<BrowserPage>>(),
        );
        final BrowserOutcome<String> fetched = await s.evaluate(
          'fetch("https://u12-replay-check.invalid/x").then(function () { return "reached"; }, function () { return "failed"; })',
        );
        expect(fetched.valueOrNull, '"failed"');
        final List<String> refused =
            ((await port.debugState())['refusedRequests']! as List<Object?>)
                .cast<String>();
        _receipt('replay-fails-closed', <String, Object?>{
          'blockedLoad': '$blocked',
          'pageFetch': fetched.valueOrNull,
          'offlineProxy': port.info['offlineProxy'],
          'refusedRequests': refused,
        });
        expect(refused.any((String l) => l.contains('example.com')), isTrue);
        expect(
          refused.any((String l) => l.contains('u12-replay-check.invalid')),
          isTrue,
        );
        await s.close();
      } finally {
        await port.dispose();
      }
    });

    test('navigation: status codes, a refused connection, and the scheme policy on redirects', () async {
      final AndroidWebViewBrowserPort port = await _startPort();
      try {
        final AndroidWebViewBrowserSession s = await _open(port, 'a');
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
        _receipt('navigation', <String, Object?>{
          'ok': '${ok.valueOrNull?.statusCode}',
          'missing': '${missing.valueOrNull?.statusCode}',
          'closedPort': '$gone',
          'redirectToFile': '$toFile',
        });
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

    test('cookies, user agent, language, binary and UTF-8 stay consistent and per source', () async {
      final AndroidWebViewBrowserPort port = await _startPort();
      try {
        final AndroidWebViewBrowserSession a = await _open(
          port,
          'a',
          ua: paperbackDefaultUserAgent,
        );
        final AndroidWebViewBrowserSession b = await _open(port, 'b');
        final Map<String, Object?> data = await verifyMobileBrowserConsistency(
          server: _server,
          a: a,
          b: b,
          updatedUserAgent: 'U12-UA/1.0',
        );
        _receipt('consistency', data);
        await a.close();
        await b.close();
      } finally {
        await port.dispose();
      }
    });

    test('request observation: navigations and subresources with the headers WebView reports', () async {
      final AndroidWebViewBrowserPort port = await _startPort();
      try {
        final AndroidWebViewBrowserSession s = await _open(port, 'a');
        final observed = <BrowserRequest>[];
        expect(
          await s.setRequestObserver(observed.add),
          isA<BrowserCompleted<void>>(),
        );
        expect(
          await s.loadUrl(
            _server.url('/page'),
            headers: const <String, String>{'X-Contract': 'yes'},
          ),
          isA<BrowserCompleted<BrowserPage>>(),
        );
        await s.evaluate(
          'fetch("/echo").then(function (r) { return r.text(); })',
        );
        final BrowserRequest main = observed.firstWhere(
          (BrowserRequest r) => r.url == _server.url('/page'),
        );
        final BrowserRequest sub = observed.firstWhere(
          (BrowserRequest r) => r.url == _server.url('/echo'),
        );
        _receipt('request-observation', <String, Object?>{
          'mainHeaders': main.headers.keys.toList(),
          'subresourceHeaders': sub.headers.keys.toList(),
          'clientHintsSeen':
              main.header('sec-ch-ua') != null ||
              sub.header('sec-ch-ua') != null,
        });
        expect(main.mainFrame, isTrue);
        expect(main.header('x-contract'), 'yes');
        expect(sub.mainFrame, isFalse);
        await s.close();
      } finally {
        await port.dispose();
      }
    });

    test('interaction: user close, timeout and cancel; Activity recreation keeps the WebView and its pending script', () async {
      final AndroidWebViewBrowserPort port = await _startPort(
        allowInteraction: true,
      );
      try {
        final AndroidWebViewBrowserSession s = await _open(port, 'a');
        expect(
          await s.loadUrl(_server.url('/page')),
          isA<BrowserCompleted<BrowserPage>>(),
        );
        _server.hold();
        final Future<BrowserOutcome<String>> held = s.evaluate(
          'fetch("/held").then(function (r) { return r.text(); }).then(function () { return document.title; })',
        );
        final Future<BrowserOutcome<void>> shown = s.showForInteraction(
          timeout: const Duration(seconds: 60),
        );
        await _waitUntil(
          () async => (await port.debugState())['interactionActivity'] == s.id,
          'the Activity to show',
        );
        await Future<void>.delayed(
          const Duration(seconds: 1),
        ); // visible on the device for the record
        expect(await port.debugRecreateInteraction(), isTrue);
        await Future<void>.delayed(const Duration(seconds: 1));
        expect(await port.debugRecreateInteraction(), isTrue);
        await _waitUntil(
          () async => (await port.debugState())['interactionActivity'] == s.id,
          'the Activity to return',
        );
        _server.release();
        expect(
          (await held).valueOrNull,
          '"contract"',
          reason: 'the script survived two Activity recreations',
        );
        expect(s.isShowingInteraction, isTrue);
        expect(await port.debugCloseInteractionAsUser(), isTrue);
        final BrowserOutcome<void> closed = await shown;
        expect(closed, isA<BrowserCompleted<void>>());
        expect((await s.evaluate('1 + 1')).valueOrNull, '2');

        final BrowserOutcome<void> timedOut = await s.showForInteraction(
          timeout: const Duration(seconds: 2),
        );
        expect(timedOut, isA<BrowserInteractionRequired<void>>());
        await _waitUntil(
          () async => (await port.debugState())['interactionActivity'] == null,
          'the Activity to hide',
        );

        final cancel = CancellationSource();
        final Future<BrowserOutcome<void>> cancelled = s.showForInteraction(
          timeout: const Duration(seconds: 60),
          cancel: cancel.token,
        );
        await _waitUntil(
          () async => (await port.debugState())['interactionActivity'] == s.id,
          'the Activity again',
        );
        cancel.cancel('operation deadline');
        expect(await cancelled, isA<BrowserCancelled<void>>());
        _receipt('interaction', <String, Object?>{
          'closedByUser': '$closed',
          'timeout': '$timedOut',
          'recreations': 2,
        });
        await s.close();
      } finally {
        _server.release();
        await port.dispose();
      }
    }, timeout: const Timeout(Duration(minutes: 3)));

    test('executeInWebView: cookies round-trip; survives Activity recreation; interaction-required while backgrounded', () async {
      final AndroidWebViewBrowserPort port = await _startPort(
        allowInteraction: true,
      );
      final SourceIdentity source = _source('pb');
      final InProcessBrowserChannel channel = _channel(port, source);
      try {
        final PaperbackBrowser browser = _paperbackBrowser(
          channel,
          source.sourceId,
        );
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

        // An execution in flight while the interaction Activity is recreated.
        _server.hold();
        final Future<Map<String, Object?>> inFlight = browser.execute(
          WebViewExecution(
            html: '<html><body>pb</body></html>',
            baseUrl: _server.url('/').toString(),
            inject: 'const r = await fetch("/held"); return await r.text();',
          ),
          CancellationToken.none,
        );
        final AndroidWebViewBrowserSession other = await _open(port, 'other');
        await other.loadUrl(_server.url('/page'));
        final cancelShow = CancellationSource();
        final Future<BrowserOutcome<void>> shown = other.showForInteraction(
          timeout: const Duration(seconds: 60),
          cancel: cancelShow.token,
        );
        await _waitUntil(
          () async =>
              (await port.debugState())['interactionActivity'] == other.id,
          'the Activity',
        );
        expect(await port.debugRecreateInteraction(), isTrue);
        await Future<void>.delayed(const Duration(milliseconds: 800));
        _server.release();
        final Map<String, Object?> survived = await inFlight;
        expect(survived['result'], 'released');
        cancelShow.cancel('done');
        expect(await shown, isA<BrowserCancelled<void>>());
        await other.close();

        // Backgrounded: no visible Activity can serve the source.
        port.setBackgroundedOverride(true);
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
        port.setBackgroundedOverride(null);
        expect(background, isA<InteractionRequiredFailure>());
        _receipt('execute-in-webview', <String, Object?>{
          'result': done['result'],
          'survivedRecreation': survived['result'],
          'backgrounded': '$background',
        });
      } finally {
        _server.release();
        await channel.close();
        await port.dispose();
      }
    }, timeout: const Timeout(Duration(minutes: 3)));

    test(
      'executeInWebView rejects late callbacks after session disposal',
      () async {
        final AndroidWebViewBrowserPort port = await _startPort();
        final SourceIdentity source = _source('late');
        final InProcessBrowserChannel channel = _channel(port, source);
        try {
          final PaperbackBrowser browser = _paperbackBrowser(
            channel,
            source.sourceId,
          );
          _server.hold();
          Object? failure;
          final Future<void> pending = browser
              .execute(
                WebViewExecution(
                  html: '<html><body>late</body></html>',
                  baseUrl: _server.url('/').toString(),
                  inject:
                      'const r = await fetch("/held"); return await r.text();',
                ),
                CancellationToken.none,
              )
              .then<void>(
                (_) => failure = 'completed',
                onError: (Object e) => failure = e,
              );
          await _waitUntil(
            () => port.sessions.isNotEmpty,
            'the session to open',
          );
          final AndroidWebViewBrowserSession s = port.sessions.values.single;
          await Future<void>.delayed(const Duration(milliseconds: 500));
          await port.fence(2); // the conversion's generation moves on: disposal
          await pending;
          _server.release();
          await Future<void>.delayed(const Duration(seconds: 1));
          _receipt('late-callbacks', <String, Object?>{
            'outcome': '$failure',
            'pending': s.pendingOperations,
          });
          expect(failure, isA<PaperbackBrowserException>());
          expect(s.isClosed, isTrue);
          expect(s.pendingOperations, 0);
          expect(port.sessions, isEmpty);
        } finally {
          _server.release();
          await channel.close();
          await port.dispose();
        }
      },
    );

    test('0.8 Cloudflare bypass: shown in the interaction Activity when interactive, interaction-required unattended', () async {
      final SourceIdentity source = _source('cf');
      final Uri url = _server.url('/cf');
      // Unattended: the challenge is not shown and the bypass fails by name.
      final AndroidWebViewBrowserPort unattended = await _startPort();
      final InProcessBrowserChannel quiet = _channel(unattended, source);
      Object? unattendedFailure;
      try {
        await _paperbackBrowser(quiet, source.sourceId).bypassCloudflare(
          CloudflareBypass(url: url.toString()),
          CancellationToken.none,
          autoSolveWait: const Duration(seconds: 1),
        );
      } on PaperbackBrowserException catch (e) {
        unattendedFailure = e.failure;
      } finally {
        await quiet.close();
        await unattended.dispose();
      }
      expect(unattendedFailure, isA<InteractionRequiredFailure>());

      // Interactive: the user solves it in the Activity, then closes it.
      final AndroidWebViewBrowserPort port = await _startPort(
        allowInteraction: true,
      );
      final InProcessBrowserChannel channel = _channel(port, source);
      try {
        final Future<Map<String, Object?>> bypass =
            _paperbackBrowser(channel, source.sourceId).bypassCloudflare(
              CloudflareBypass(url: url.toString()),
              CancellationToken.none,
              autoSolveWait: const Duration(seconds: 1),
            );
        await _waitUntil(
          () async => (await port.debugState())['interactionActivity'] != null,
          'the challenge Activity',
          bound: const Duration(seconds: 30),
        );
        final AndroidWebViewBrowserSession s = port.sessions.values.single;
        // The "user" passes the challenge: the clearance cookie, then the site.
        await s.setCookie(
          url,
          const BrowserCookie(name: 'cf_clearance', value: 'solved'),
        );
        expect(await s.loadUrl(url), isA<BrowserCompleted<BrowserPage>>());
        expect(await port.debugCloseInteractionAsUser(), isTrue);
        final Map<String, Object?> cleared = await bypass;
        final cookieNames = <String>[
          for (final Object? c in cleared['cookies']! as List<Object?>)
            (c! as Map<String, Object?>)['name']! as String,
        ];
        _receipt('cloudflare-bypass', <String, Object?>{
          'unattended': '$unattendedFailure',
          'cookieNames': cookieNames,
          'userAgent': cleared['userAgent'] != null,
        });
        expect(cookieNames, contains('cf_clearance'));
        expect(port.sessions, isEmpty);
      } finally {
        await channel.close();
        await port.dispose();
      }
    }, timeout: const Timeout(Duration(minutes: 3)));

    test('JNI global references return to baseline after repeated session open and close', () async {
      final AndroidWebViewBrowserPort port = await _startPort();
      try {
        Future<void> cycle() async {
          final AndroidWebViewBrowserSession s = await _open(port, 'jni');
          await s.loadUrl(_server.url('/page'));
          await s.evaluate('1 + 1');
          await s.close();
        }

        await cycle();
        await Future<void>.delayed(const Duration(milliseconds: 500));
        final Map<String, Object?> before =
            AndroidSourceRuntime.jniGlobalReferenceSummary();
        const rounds = 10;
        for (var i = 0; i < rounds; i++) {
          await cycle();
        }
        await Future<void>.delayed(const Duration(milliseconds: 500));
        final Map<String, Object?> after =
            AndroidSourceRuntime.jniGlobalReferenceSummary();
        int owned(Map<String, Object?> s) {
          var n = 0;
          for (final MapEntry<String, Object?> e
              in ((s['classes'] as Map<String, Object?>?) ??
                      const <String, Object?>{})
                  .entries) {
            if (e.key.contains('sourceruntime') ||
                e.key.contains('PortProxy') ||
                e.key.contains('jni')) {
              n += (e.value! as num).toInt();
            }
          }
          return n;
        }

        _receipt('jni-references', <String, Object?>{
          'rounds': rounds,
          'totalBefore': before['total'],
          'totalAfter': after['total'],
          'ownedBefore': owned(before),
          'ownedAfter': owned(after),
        });
        expect(owned(after) - owned(before), lessThanOrEqualTo(2));
      } finally {
        await port.dispose();
      }
    }, timeout: const Timeout(Duration(minutes: 3)));
  });
}

final class _FakeProvider implements SourceProvider {
  _FakeProvider(this.ecosystem);

  @override
  final String ecosystem;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
