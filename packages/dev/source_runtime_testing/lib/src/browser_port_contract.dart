import 'dart:async';
import 'dart:convert';

import 'package:checks/checks.dart';
import 'package:source_runtime/source_contracts.dart';
import 'package:source_runtime_testing/src/fake_browser_port.dart';
import 'package:test/scaffolding.dart';
import 'package:test/scaffolding.dart' as scaffolding show test;

/// Drives one `BrowserPort` implementation through the contract suite.
///
/// Implemented once per platform (fake, desktop helper, iOS, Android). The
/// harness owns the real resources: it serves pages, starts and kills the
/// helper or app process, and builds scripts in the platform's terms.
abstract interface class BrowserPortHarness {
  /// Starts (or restarts after [kill]) the implementation. Implementations
  /// with a persistent store must wipe source data during start-up.
  Future<BrowserPort> start();

  /// Terminates the implementation abruptly, without closing sessions.
  Future<void> kill();

  /// Normal teardown after each test.
  Future<void> stop();

  /// An http(s) page the harness serves; its title is `contract`.
  Uri get pageUrl;

  /// An http(s) URL that redirects to a `file:` URL.
  Uri get redirectToFileUrl;

  /// Whether a visible interaction can be shown in this environment.
  bool get canShowInteraction;

  /// A script that completes with [resultJson] only after [releaseHeld].
  String heldScript(String resultJson);

  /// Releases every evaluation started from a [heldScript].
  Future<void> releaseHeld();

  /// An http(s) page the harness serves that embeds one child frame from a
  /// different origin (another host or port).
  Uri get crossOriginFramePageUrl;

  /// A script, evaluated in the top frame of [crossOriginFramePageUrl], that
  /// makes its cross-origin child frame call
  /// `window.<name>.postMessage(message)`. It completes once the frame has
  /// made the call.
  String crossOriginFramePostScript(String name, String message);
}

/// A [BrowserPortHarness] that can act as the user of a shown interaction
/// window (protocol 1.3). Optional: the contract cases that need a user
/// closing the window pass trivially for a harness that does not implement
/// it, and are named in the suite so an implementation can list them.
abstract interface class InteractiveBrowserPortHarness implements BrowserPortHarness {
  /// Waits until a window shown by `showForInteraction` is visible, then
  /// closes it as a user would (the window's close button, not an API call
  /// that cancels the show).
  Future<void> closeInteractionWindow();
}

/// Page scripts the contract suite evaluates.
abstract final class BrowserContractScripts {
  /// A promise already resolved with [json].
  static String resolvedPromise(String json) => 'Promise.resolve($json)';

  /// A promise that resolves with [json] after [delay] (a `setTimeout`).
  static String delayedPromise(String json, Duration delay) =>
      'new Promise(function(r){setTimeout(function(){r($json);},${delay.inMilliseconds});})';

  /// A promise rejected with `new Error(message)`.
  static String rejectedPromise(String message) => 'Promise.reject(new Error(${jsonEncode(message)}))';
}

/// Waits until [messages] contains [expected]; fails after a bound so a
/// platform that never delivers fails the test instead of hanging it.
Future<void> _waitFor(List<String> messages, String expected) =>
    _waitUntil(() => messages.contains(expected), () => 'Message "$expected" was not delivered; got $messages');

Future<void> _waitUntil(bool Function() condition, String Function() failure) async {
  final DateTime deadline = DateTime.now().add(const Duration(seconds: 10));
  while (!condition()) {
    if (DateTime.now().isAfter(deadline)) throw StateError(failure());
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

SourceIdentity _source(String id) => SourceIdentity(
  ecosystem: 'contract',
  packageId: 'contract.package',
  sourceId: id,
  artifact: const ArtifactBinding(sha256: '00', kind: 'test', version: '1'),
);

/// Registers the reusable `BrowserPort` contract tests, creating a fresh
/// harness with [createHarness] for every test.
///
/// [knownFailures] maps a contract test's own description (without its
/// group names) to the reason that implementation cannot pass it yet; those
/// tests are skipped with that reason. Use it only for a documented
/// follow-up, never to weaken the contract. A key that names no contract
/// test fails the suite, so a stale entry cannot linger.
void runBrowserPortContractSuite(
  String name,
  BrowserPortHarness Function() createHarness, {
  Map<String, String> knownFailures = const <String, String>{},
}) {
  final registered = <String>{};
  void test(String description, FutureOr<void> Function() body) {
    registered.add(description);
    scaffolding.test(description, body, skip: knownFailures[description]);
  }

  group('BrowserPort contract: $name', () {
    late BrowserPortHarness harness;
    late BrowserPort port;
    final SourceIdentity sourceA = _source('a');
    final SourceIdentity sourceB = _source('b');

    Future<BrowserSession> open(SourceIdentity source, {int generation = 1}) async {
      final BrowserOutcome<BrowserSession> opened = await port.openSession(
        BrowserSessionRequest(source: source, generation: generation),
      );
      check(opened).isA<BrowserCompleted<BrowserSession>>();
      return opened.valueOrNull!;
    }

    Future<void> seedStorage(BrowserSession s) async {
      check(await s.loadUrl(harness.pageUrl)).isA<BrowserCompleted<BrowserPage>>();
      check(
        await s.setCookie(harness.pageUrl, const BrowserCookie(name: 'token', value: 'secret-cookie')),
      ).isA<BrowserCompleted<void>>();
      check(await s.evaluate('document.cookie = "js=1"')).isA<BrowserCompleted<String>>();
      check(await s.evaluate('localStorage.setItem("k", "v")')).isA<BrowserCompleted<String>>();
      check((await s.getCookies(harness.pageUrl)).valueOrNull!).isNotEmpty();
    }

    Future<void> expectNoStorage(BrowserSession s) async {
      check(await s.loadUrl(harness.pageUrl)).isA<BrowserCompleted<BrowserPage>>();
      check((await s.getCookies(harness.pageUrl)).valueOrNull!).isEmpty();
      check((await s.evaluate('localStorage.getItem("k")')).valueOrNull).equals('null');
    }

    setUp(() async {
      harness = createHarness();
      port = await harness.start();
    });

    tearDown(() => harness.stop());

    group('allowed schemes', () {
      test('loads an http(s) page', () async {
        final BrowserSession s = await open(sourceA);
        final BrowserOutcome<BrowserPage> loaded = await s.loadUrl(harness.pageUrl);
        check(loaded).isA<BrowserCompleted<BrowserPage>>();
        check(loaded.valueOrNull!.finalUrl).equals(harness.pageUrl);
        check((await s.evaluate('document.title')).valueOrNull).equals(jsonEncode('contract'));
      });

      test('loads about:blank', () async {
        final BrowserSession s = await open(sourceA);
        check(await s.loadUrl(Uri.parse('about:blank'))).isA<BrowserCompleted<BrowserPage>>();
      });

      test('loads data with an http(s) base URL', () async {
        final BrowserSession s = await open(sourceA);
        check(
          await s.loadData('<html><title>t</title></html>', baseUrl: Uri.parse('https://example.org/')),
        ).isA<BrowserCompleted<BrowserPage>>();
      });

      test('refuses loading forbidden URL schemes', () async {
        final BrowserSession s = await open(sourceA);
        for (final url in <String>[
          'file:///etc/passwd',
          'file:///C:/Windows/win.ini',
          'content://com.example/data',
          'app://local/index.html',
          'javascript:alert(1)',
          'data:text/html,<p>x</p>',
        ]) {
          check(because: url, await s.loadUrl(Uri.parse(url))).isA<BrowserCapabilityUnavailable<BrowserPage>>();
        }
      });

      test('refuses a redirect to file://', () async {
        final BrowserSession s = await open(sourceA);
        check(await s.loadUrl(harness.redirectToFileUrl)).isA<BrowserCapabilityUnavailable<BrowserPage>>();
      });

      test('refuses loadData with forbidden base URLs', () async {
        final BrowserSession s = await open(sourceA);
        for (final base in <String>['file:///tmp/', 'about:blank', 'app://local/']) {
          check(
            because: base,
            await s.loadData('<p>x</p>', baseUrl: Uri.parse(base)),
          ).isA<BrowserCapabilityUnavailable<BrowserPage>>();
        }
      });
    });

    group('storage', () {
      test('leaves no cookies or web storage after a session closes', () async {
        final BrowserSession first = await open(sourceA);
        await seedStorage(first);
        check(await first.close()).isA<BrowserCompleted<void>>();
        await expectNoStorage(await open(sourceA));
      });

      test('leaves no cookies or web storage after a mid-session kill and restart', () async {
        final BrowserSession first = await open(sourceA);
        await seedStorage(first);
        await harness.kill();
        port = await harness.start();
        await expectNoStorage(await open(sourceA));
      });

      test('scopes cookies and web storage to the source', () async {
        final BrowserSession a = await open(sourceA);
        await seedStorage(a);
        await expectNoStorage(await open(sourceB));
      });

      test('a domain cookie is not sent to a host that only ends with its domain', () async {
        final BrowserSession s = await open(sourceA);
        check(await s.loadUrl(harness.pageUrl)).isA<BrowserCompleted<BrowserPage>>();
        final String host = harness.pageUrl.host;
        check(
          await s.setCookie(harness.pageUrl, BrowserCookie(name: 'scoped', value: '1', domain: host)),
        ).isA<BrowserCompleted<void>>();
        check(
          (await s.getCookies(harness.pageUrl)).valueOrNull!.map((BrowserCookie c) => c.name),
        ).contains('scoped');
        final List<BrowserCookie> lookalike = (await s.getCookies(
          harness.pageUrl.replace(host: 'evil$host'),
        )).valueOrNull!;
        check(lookalike.map((BrowserCookie c) => c.name)).not((Subject<Iterable<String>> it) => it.contains('scoped'));
      });

      test('operations on a closed session are cancelled', () async {
        final BrowserSession s = await open(sourceA);
        await s.close();
        check(await s.loadUrl(harness.pageUrl)).isA<BrowserCancelled<BrowserPage>>();
        check(await s.evaluate('1 + 1')).isA<BrowserCancelled<String>>();
      });
    });

    group('generation fencing and cancellation', () {
      test('a late callback after a generation change never resolves a newer request', () async {
        final BrowserSession old = await open(sourceA);
        check(await old.loadUrl(harness.pageUrl)).isA<BrowserCompleted<BrowserPage>>();
        final Future<BrowserOutcome<String>> stale = old.evaluate(harness.heldScript('"old"'));
        await port.fence(2);
        final BrowserSession current = await open(sourceA, generation: 2);
        check(await current.loadUrl(harness.pageUrl)).isA<BrowserCompleted<BrowserPage>>();
        final Future<BrowserOutcome<String>> fresh = current.evaluate(harness.heldScript('"new"'));
        await harness.releaseHeld();
        check(await stale).isA<BrowserCancelled<String>>();
        check((await fresh).valueOrNull).equals('"new"');
      });

      test('refuses to open a session for a fenced generation', () async {
        await port.fence(5);
        final BrowserOutcome<BrowserSession> opened = await port.openSession(
          BrowserSessionRequest(source: sourceA, generation: 4),
        );
        check(opened).isA<BrowserCancelled<BrowserSession>>();
      });

      test('a cancelled operation resolves as cancelled', () async {
        final BrowserSession s = await open(sourceA);
        check(await s.loadUrl(harness.pageUrl)).isA<BrowserCompleted<BrowserPage>>();
        final cancel = CancellationSource();
        final Future<BrowserOutcome<String>> pending = s.evaluate(harness.heldScript('1'), cancel: cancel.token);
        cancel.cancel('user cancelled');
        check(await pending).isA<BrowserCancelled<String>>();
        await harness.releaseHeld();
      });
    });

    group('scripts, messages and interaction', () {
      test('evaluates a script and returns its JSON result', () async {
        final BrowserSession s = await open(sourceA);
        check(await s.loadUrl(harness.pageUrl)).isA<BrowserCompleted<BrowserPage>>();
        check((await s.evaluate('1 + 1')).valueOrNull).equals('2');
      });

      test('delivers window.<name>.postMessage(string) to the registered handler', () async {
        final BrowserSession s = await open(sourceA);
        check(await s.loadUrl(harness.pageUrl)).isA<BrowserCompleted<BrowserPage>>();
        final messages = <String>[];
        check(await s.setMessageHandler('bridge', messages.add)).isA<BrowserCompleted<void>>();
        check(
          await s.evaluate(BrowserMessageChannel.postScript('bridge', 'hello')),
        ).isA<BrowserCompleted<String>>();
        await _waitFor(messages, 'hello');
        check(messages).deepEquals(<String>['hello']);
      });

      test('delivers messages from loadData content with an http(s) base URL', () async {
        final BrowserSession s = await open(sourceA);
        final messages = <String>[];
        check(await s.setMessageHandler('bridge', messages.add)).isA<BrowserCompleted<void>>();
        check(
          await s.loadData('<html><title>challenge</title></html>', baseUrl: Uri.parse('https://example.org/')),
        ).isA<BrowserCompleted<BrowserPage>>();
        await s.evaluate(BrowserMessageChannel.postScript('bridge', 'solved'));
        await _waitFor(messages, 'solved');
        check(messages).deepEquals(<String>['solved']);
      });

      test('a channel registered before a load is present in the loaded page', () async {
        final BrowserSession s = await open(sourceA);
        final messages = <String>[];
        check(await s.setMessageHandler('bridge', messages.add)).isA<BrowserCompleted<void>>();
        check(await s.loadUrl(harness.pageUrl)).isA<BrowserCompleted<BrowserPage>>();
        await s.evaluate(BrowserMessageChannel.postScript('bridge', 'after load'));
        await _waitFor(messages, 'after load');
        check(messages).deepEquals(<String>['after load']);
      });

      test('a removed channel delivers nothing', () async {
        final BrowserSession s = await open(sourceA);
        check(await s.loadUrl(harness.pageUrl)).isA<BrowserCompleted<BrowserPage>>();
        final removed = <String>[];
        final kept = <String>[];
        check(await s.setMessageHandler('gone', removed.add)).isA<BrowserCompleted<void>>();
        check(await s.setMessageHandler('kept', kept.add)).isA<BrowserCompleted<void>>();
        check(await s.setMessageHandler('gone', null)).isA<BrowserCompleted<void>>();
        // The page may throw once the object is gone; only delivery matters.
        await s.evaluate(BrowserMessageChannel.postScript('gone', 'x'));
        await s.evaluate(BrowserMessageChannel.postScript('kept', 'marker'));
        await _waitFor(kept, 'marker');
        check(removed).isEmpty();
      });

      test('drops messages from a frame whose origin differs from the loaded page', () async {
        final BrowserSession s = await open(sourceA);
        check(await s.loadUrl(harness.crossOriginFramePageUrl)).isA<BrowserCompleted<BrowserPage>>();
        final messages = <String>[];
        check(await s.setMessageHandler('bridge', messages.add)).isA<BrowserCompleted<void>>();
        check(
          await s.evaluate(harness.crossOriginFramePostScript('bridge', 'cross-origin')),
        ).isA<BrowserCompleted<String>>();
        // Same-origin marker posted afterwards: once it arrives, any delivery
        // of the cross-origin message would have happened.
        await s.evaluate(BrowserMessageChannel.postScript('bridge', 'same-origin'));
        await _waitFor(messages, 'same-origin');
        check(messages).deepEquals(<String>['same-origin']);
      });

      test('drops messages posted from about:blank', () async {
        final BrowserSession s = await open(sourceA);
        final blank = <String>[];
        check(await s.setMessageHandler('bridge', blank.add)).isA<BrowserCompleted<void>>();
        check(await s.loadUrl(Uri.parse('about:blank'))).isA<BrowserCompleted<BrowserPage>>();
        await s.evaluate(BrowserMessageChannel.postScript('bridge', 'blank'));
        check(await s.loadUrl(harness.pageUrl)).isA<BrowserCompleted<BrowserPage>>();
        await s.evaluate(BrowserMessageChannel.postScript('bridge', 'page'));
        await _waitFor(blank, 'page');
        check(blank).deepEquals(<String>['page']);
      });

      test('refuses invalid channel names', () async {
        final BrowserSession s = await open(sourceA);
        for (final name in <String>['', '1bridge', 'a.b', 'a-b', 'a b', 'x;alert(1)']) {
          check(because: name, await s.setMessageHandler(name, (_) {})).isA<BrowserCapabilityUnavailable<void>>();
        }
      });

      test('showForInteraction reports interaction-required without a display', () async {
        // With a display, the interaction completion cases cover the show.
        if (harness.canShowInteraction) {
          markTestSkipped('the harness has a display; the interaction completion cases cover the show');
          return;
        }
        final BrowserSession s = await open(sourceA);
        final BrowserOutcome<void> shown = await s.showForInteraction(timeout: const Duration(seconds: 1));
        check(shown).isA<BrowserInteractionRequired<void>>();
      });

      test('accepts "ipc" as a channel name without breaking evaluation or other channels', () async {
        final BrowserSession s = await open(sourceA);
        check(await s.loadUrl(harness.pageUrl)).isA<BrowserCompleted<BrowserPage>>();
        final ipc = <String>[];
        final other = <String>[];
        check(await s.setMessageHandler('ipc', ipc.add)).isA<BrowserCompleted<void>>();
        check(await s.setMessageHandler('bridge', other.add)).isA<BrowserCompleted<void>>();
        await s.evaluate(BrowserMessageChannel.postScript('ipc', 'via ipc'));
        await _waitFor(ipc, 'via ipc');
        check((await s.evaluate('1 + 1')).valueOrNull).equals('2');
        await s.evaluate(BrowserMessageChannel.postScript('bridge', 'via bridge'));
        await _waitFor(other, 'via bridge');
        // Still delivered after a navigation re-installs the channels.
        check(await s.loadUrl(harness.pageUrl)).isA<BrowserCompleted<BrowserPage>>();
        await s.evaluate(BrowserMessageChannel.postScript('ipc', 'after load'));
        await _waitFor(ipc, 'after load');
        check(ipc).deepEquals(<String>['via ipc', 'after load']);
      });
    });

    group('evaluate and promises', () {
      test('evaluate reports a throwing script as a script error or null', () async {
        final BrowserSession s = await open(sourceA);
        check(await s.loadUrl(harness.pageUrl)).isA<BrowserCompleted<BrowserPage>>();
        final BrowserOutcome<String> thrown = await s.evaluate('throw new Error("contract-boom")');
        if (thrown is BrowserScriptError<String>) {
          check(thrown.message).contains('contract-boom');
        } else {
          check(thrown)
              .isA<BrowserCompleted<String>>()
              .has((BrowserCompleted<String> c) => c.value, 'value')
              .equals('null');
        }
        check(thrown.androidCompatible.valueOrNull).equals('null');
        // A script that returns null is still a completed null.
        check(await s.evaluate('localStorage.getItem("absent")')).isA<BrowserCompleted<String>>();
      });

      test('evaluate awaits a returned promise and reports its settled value', () async {
        final BrowserSession s = await open(sourceA);
        check(await s.loadUrl(harness.pageUrl)).isA<BrowserCompleted<BrowserPage>>();
        check((await s.evaluate(BrowserContractScripts.resolvedPromise('42'))).valueOrNull).equals('42');
        check(
          (await s.evaluate(
            BrowserContractScripts.delayedPromise('"later"', const Duration(milliseconds: 50)),
          )).valueOrNull,
        ).equals('"later"');
      });

      test('a rejected promise is a throwing script', () async {
        final BrowserSession s = await open(sourceA);
        check(await s.loadUrl(harness.pageUrl)).isA<BrowserCompleted<BrowserPage>>();
        final BrowserOutcome<String> rejected = await s.evaluate(
          BrowserContractScripts.rejectedPromise('contract-reject'),
        );
        if (rejected is BrowserScriptError<String>) {
          check(rejected.message).contains('contract-reject');
        } else {
          check(rejected.valueOrNull).equals('null');
        }
      });
    });

    group('interaction completion', () {
      test('the interaction ends when the page signals completion, and the session stays usable', () async {
        final BrowserSession s = await open(sourceA);
        check(await s.loadUrl(harness.pageUrl)).isA<BrowserCompleted<BrowserPage>>();
        final done = Completer<void>();
        check(
          await s.setMessageHandler('solved', (_) {
            if (!done.isCompleted) done.complete();
          }),
        ).isA<BrowserCompleted<void>>();
        final Future<BrowserOutcome<BrowserInteractionEnd>> shown = showBrowserInteraction(
          s,
          timeout: const Duration(seconds: 10),
          completion: done.future,
        );
        if (!harness.canShowInteraction) {
          check(await shown).isA<BrowserInteractionRequired<BrowserInteractionEnd>>();
          return;
        }
        await s.evaluate(BrowserMessageChannel.postScript('solved', 'ok'));
        check(await shown)
            .isA<BrowserCompleted<BrowserInteractionEnd>>()
            .has((BrowserCompleted<BrowserInteractionEnd> c) => c.value, 'value')
            .equals(BrowserInteractionEnd.completedByPage);
        check((await s.evaluate('1 + 1')).valueOrNull).equals('2');
      });

      test('the interaction times out as interaction-required and leaves the session open', () async {
        final BrowserSession s = await open(sourceA);
        check(await s.loadUrl(harness.pageUrl)).isA<BrowserCompleted<BrowserPage>>();
        final watch = Stopwatch()..start();
        final BrowserOutcome<BrowserInteractionEnd> shown = await showBrowserInteraction(
          s,
          timeout: const Duration(milliseconds: 300),
        );
        check(shown)
            .isA<BrowserInteractionRequired<BrowserInteractionEnd>>()
            .has((BrowserInteractionRequired<BrowserInteractionEnd> o) => o.reason.trim(), 'reason')
            .isNotEmpty();
        if (harness.canShowInteraction) {
          check(watch.elapsed).isGreaterOrEqual(const Duration(milliseconds: 250));
        }
        check((await s.evaluate('1 + 1')).valueOrNull).equals('2');
      });

      test('a cancelled interaction resolves as cancelled and leaves the session open', () async {
        final BrowserSession s = await open(sourceA);
        check(await s.loadUrl(harness.pageUrl)).isA<BrowserCompleted<BrowserPage>>();
        final cancel = CancellationSource();
        final Future<BrowserOutcome<BrowserInteractionEnd>> shown = showBrowserInteraction(
          s,
          timeout: const Duration(seconds: 10),
          cancel: cancel.token,
        );
        if (!harness.canShowInteraction) {
          check(await shown).isA<BrowserInteractionRequired<BrowserInteractionEnd>>();
          return;
        }
        await Future<void>.delayed(const Duration(milliseconds: 100));
        cancel.cancel('contract cancel');
        check(await shown).isA<BrowserCancelled<BrowserInteractionEnd>>();
        check((await s.evaluate('1 + 1')).valueOrNull).equals('2');
      });

      test('the interaction completes when the user closes the window', () async {
        final h = harness;
        if (h is! InteractiveBrowserPortHarness || !h.canShowInteraction) {
          markTestSkipped('needs an interactive harness with a display (a user closing the window)');
          return;
        }
        final BrowserSession s = await open(sourceA);
        check(await s.loadUrl(harness.pageUrl)).isA<BrowserCompleted<BrowserPage>>();
        final Future<BrowserOutcome<BrowserInteractionEnd>> shown = showBrowserInteraction(
          s,
          timeout: const Duration(seconds: 10),
        );
        await h.closeInteractionWindow();
        check(await shown)
            .isA<BrowserCompleted<BrowserInteractionEnd>>()
            .has((BrowserCompleted<BrowserInteractionEnd> c) => c.value, 'value')
            .equals(BrowserInteractionEnd.closedByUser);
        check((await s.evaluate('1 + 1')).valueOrNull).equals('2');
      });

      test('closing the session ends a shown interaction as cancelled', () async {
        if (!harness.canShowInteraction) {
          markTestSkipped('needs a display (a shown window to end by closing the session)');
          return;
        }
        final BrowserSession s = await open(sourceA);
        check(await s.loadUrl(harness.pageUrl)).isA<BrowserCompleted<BrowserPage>>();
        final Future<BrowserOutcome<BrowserInteractionEnd>> shown = showBrowserInteraction(
          s,
          timeout: const Duration(seconds: 10),
        );
        await Future<void>.delayed(const Duration(milliseconds: 100));
        check(await s.close()).isA<BrowserCompleted<void>>();
        check(await shown).isA<BrowserCancelled<BrowserInteractionEnd>>();
      });
    });

    test('every known failure names a contract test', () {
      check(knownFailures.keys.where((String k) => !registered.contains(k))).isEmpty();
    });
  });
}

/// [BrowserPortHarness] for [FakeBrowserPort]. Its store outlives a killed
/// port, so the kill-and-restart test exercises start-up wiping.
class FakeBrowserPortHarness implements InteractiveBrowserPortHarness {
  FakeBrowserPortHarness({this.interactive = false, this.reportScriptErrors = true});

  final bool interactive;
  final bool reportScriptErrors;

  final FakeBrowserStore store = FakeBrowserStore();
  FakeBrowserPort? _port;

  @override
  final Uri pageUrl = Uri.parse('https://contract.test/page');

  @override
  final Uri redirectToFileUrl = Uri.parse('https://contract.test/to-file');

  @override
  final Uri crossOriginFramePageUrl = Uri.parse('https://contract.test/framed');

  /// The cross-origin child frame of [crossOriginFramePageUrl].
  final Uri crossOriginFrameUrl = Uri.parse('https://other-origin.test/frame');

  @override
  bool get canShowInteraction => interactive;

  @override
  Future<void> closeInteractionWindow() async {
    final FakeBrowserPort port = _port!;
    final DateTime deadline = DateTime.now().add(const Duration(seconds: 10));
    while (port.shownInteractions == 0) {
      if (DateTime.now().isAfter(deadline)) throw StateError('No interaction window was shown');
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    port.closeInteraction();
  }

  FakeWebPage? _resolve(Uri url) {
    if (url == pageUrl) return const FakeWebPage(html: '<html><head><title>contract</title></head></html>');
    if (url == redirectToFileUrl) return FakeWebPage(status: 302, redirectTo: Uri.parse('file:///etc/passwd'));
    if (url == crossOriginFramePageUrl) {
      return FakeWebPage(html: '<html><head><title>framed</title></head></html>', frames: <Uri>[crossOriginFrameUrl]);
    }
    return null;
  }

  @override
  Future<BrowserPort> start() async => _port = FakeBrowserPort(
    pages: _resolve,
    store: store,
    hasDisplay: interactive,
    userClosesInteraction: false,
    reportScriptErrors: reportScriptErrors,
  );

  @override
  Future<void> kill() async => _port = null;

  @override
  Future<void> stop() async {
    _port?.releaseHeld();
    _port = null;
  }

  @override
  String heldScript(String resultJson) => FakeBrowserPort.heldScript(resultJson);

  @override
  Future<void> releaseHeld() async => _port?.releaseHeld();

  @override
  String crossOriginFramePostScript(String name, String message) =>
      FakeBrowserPort.frameScript(crossOriginFrameUrl, BrowserMessageChannel.postScript(name, message));
}
