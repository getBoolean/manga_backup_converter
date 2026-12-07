// Behaviour of BrowserReverseBridge: script errors and interaction completion.
import 'dart:async';

import 'package:checks/checks.dart';
import 'package:source_runtime/source_runtime.dart';
import 'package:source_runtime_testing/source_runtime_testing.dart';
import 'package:test/scaffolding.dart';

final Uri _page = Uri.parse('https://site.test/page');

SourceIdentity _identity(String? pkg, String sourceId) => SourceIdentity(
  ecosystem: 'test',
  packageId: pkg!,
  sourceId: sourceId,
  artifact: const ArtifactBinding(sha256: 'ab', kind: 'test', version: '1'),
);

final class _Rig {
  _Rig({
    bool hasDisplay = false,
    Duration? interactionTimeout = const Duration(seconds: 1),
    FakeBrowserStore? store,
  }) : port = FakeBrowserPort(
         store: store,
         hasDisplay: hasDisplay,
         userClosesInteraction: false,
         pages: (Uri url) => url == _page ? const FakeWebPage(html: '<title>page</title>') : null,
       ) {
    bridge = BrowserReverseBridge(
      port: port,
      resolveSource: _identity,
      interactionTimeout: interactionTimeout,
      onLog: log.add,
    );
  }

  final FakeBrowserPort port;
  late final BrowserReverseBridge bridge;
  final List<String> log = <String>[];

  Future<SourceOutcome<Map<String, Object?>>> call(
    String op,
    Map<String, Object?> payload, {
    int generation = 1,
    CancellationToken? cancel,
    Duration? interactionTimeout,
  }) => bridge.handle(
    ReverseRequest(
      op: op,
      payload: payload,
      packageId: 'pkg',
      generation: generation,
      cancel: cancel ?? CancellationToken.none,
      interactionTimeout: interactionTimeout,
    ),
  );

  Future<Map<String, Object?>> ok(String op, Map<String, Object?> payload) async {
    final SourceOutcome<Map<String, Object?>> out = await call(op, payload);
    check(out.failureOrNull).isNull();
    return out.valueOrNull!;
  }

  Future<String> open() async =>
      (await ok('host.browser.open', const <String, Object?>{'sourceId': '1'}))['session']! as String;
}

void main() {
  test('a script error is reported as scriptError with null result', () async {
    final rig = _Rig();
    final String session = await rig.open();
    final Map<String, Object?> res = await rig.ok('host.browser.evaluate', <String, Object?>{
      'session': session,
      'script': 'throw new Error("boom")',
    });
    check(res).deepEquals(<String, Object?>{'result': 'null', 'scriptError': 'Error: boom'});
  });

  test('malformed reverse request payload fails with protocol-violation and closed bridge refuses requests', () async {
    final rig = _Rig();
    check(
      (await rig.call('host.browser.load', const <String, Object?>{'session': 's'})).failureOrNull,
    ).isA<ProtocolViolationFailure>();
    await rig.open();
    await rig.bridge.close();
    check(rig.port.openSessions).equals(0);
    check(
      (await rig.call('host.browser.open', const <String, Object?>{'sourceId': '1'})).failureOrNull,
    ).isA<CancelledFailure>();
    check(rig.port.openSessions).equals(0);
  });

  test('a session the bridge closes on fence reports storage deletion it could not confirm', () async {
    final store = FakeBrowserStore();
    final rig = _Rig(store: store);
    await rig.open();
    store.failDeletes = true;
    await rig.bridge.fence(2);
    check(rig.bridge.openSessionIds).isEmpty();
    check(rig.log.single)
      ..contains('generation 1 fenced')
      ..contains('BrowserCapabilityUnavailable');
  });

  test('host.browser.show requires an interaction timeout from the bridge or supervisor', () async {
    final rig = _Rig(interactionTimeout: null);
    final String session = await rig.open();
    check(
      (await rig.call('host.browser.show', <String, Object?>{'session': session})).failureOrNull,
    ).isA<CapabilityUnavailableFailure>();
    check(
      (await rig.call(
        'host.browser.show',
        <String, Object?>{'session': session},
        interactionTimeout: const Duration(seconds: 1),
      )).failureOrNull,
    ).isA<InteractionRequiredFailure>();
    await rig.bridge.close();
  });

  group('host.browser.show completion', () {
    Future<SourceOutcome<Map<String, Object?>>> show(_Rig rig, String session, {CancellationToken? cancel}) =>
        rig.call('host.browser.show', <String, Object?>{'session': session}, cancel: cancel);

    Future<void> shown(_Rig rig) async {
      while (rig.port.shownInteractions == 0) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
    }

    test('the user closing the window answers outcome closed', () async {
      final rig = _Rig(hasDisplay: true, interactionTimeout: const Duration(seconds: 10));
      final String session = await rig.open();
      final Future<SourceOutcome<Map<String, Object?>>> pending = show(rig, session);
      await shown(rig);
      rig.port.closeInteraction();
      check((await pending).valueOrNull).isNotNull().deepEquals(<String, Object?>{'outcome': 'closed'});
    });

    test('endInteraction ends the show as completed, hides the window and leaves the session usable', () async {
      final rig = _Rig(hasDisplay: true, interactionTimeout: const Duration(seconds: 10));
      final String session = await rig.open();
      final Future<SourceOutcome<Map<String, Object?>>> pending = show(rig, session);
      await shown(rig);
      await rig.ok('host.browser.endInteraction', <String, Object?>{'session': session});
      check((await pending).valueOrNull).isNotNull().deepEquals(<String, Object?>{'outcome': 'completed'});
      check(rig.port.shownInteractions).equals(0);
      check(
        (await rig.ok('host.browser.evaluate', <String, Object?>{'session': session, 'script': '1 + 1'}))['result'],
      ).equals('2');
    });

    test('the interaction bound answers interaction-required', () async {
      final rig = _Rig(hasDisplay: true, interactionTimeout: const Duration(milliseconds: 100));
      final String session = await rig.open();
      check((await show(rig, session)).failureOrNull)
          .isA<InteractionRequiredFailure>()
          .has((InteractionRequiredFailure f) => f.message, 'message')
          .contains('not completed within');
      check(rig.port.shownInteractions).equals(0);
    });

    test('cancelling the operation answers cancelled', () async {
      final rig = _Rig(hasDisplay: true, interactionTimeout: const Duration(seconds: 10));
      final String session = await rig.open();
      final cancel = CancellationSource();
      final Future<SourceOutcome<Map<String, Object?>>> pending = show(rig, session, cancel: cancel.token);
      await shown(rig);
      cancel.cancel('deadline');
      check((await pending).failureOrNull).isA<CancelledFailure>();
    });

    test('endInteraction with nothing shown is cancelled', () async {
      final rig = _Rig(hasDisplay: true);
      final String session = await rig.open();
      check(
        (await rig.call('host.browser.endInteraction', <String, Object?>{'session': session})).failureOrNull,
      ).isA<CancelledFailure>();
    });

    test('without a display the show is interaction-required at once', () async {
      final rig = _Rig();
      final String session = await rig.open();
      check((await show(rig, session)).failureOrNull).isA<InteractionRequiredFailure>();
    });
  });
}
