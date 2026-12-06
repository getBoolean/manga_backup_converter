// Protocol 1.2 and 1.3 behaviour of BrowserReverseBridge: script errors and
// interaction completion.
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

/// One emitted worker event.
typedef _Event = ({String op, Map<String, Object?> payload, int generation});

final class _Rig {
  _Rig({
    bool hasDisplay = false,
    Duration interactionTimeout = const Duration(seconds: 1),
  }) : port = FakeBrowserPort(
         hasDisplay: hasDisplay,
         userClosesInteraction: false,
         pages: (Uri url) => url == _page ? const FakeWebPage(html: '<title>page</title>') : null,
       ) {
    bridge = BrowserReverseBridge(
      port: port,
      resolveSource: _identity,
      interactionTimeout: interactionTimeout,
      emitEvent: (String op, Map<String, Object?> payload, {required int generation}) =>
          events.add((op: op, payload: payload, generation: generation)),
      onLog: log.add,
    );
  }

  final FakeBrowserPort port;
  late final BrowserReverseBridge bridge;
  final List<_Event> events = <_Event>[];
  final List<String> log = <String>[];

  Future<SourceOutcome<Map<String, Object?>>> call(
    String op,
    Map<String, Object?> payload, {
    int minor = 2,
    int generation = 1,
    CancellationToken? cancel,
  }) => bridge.handle(
    ReverseRequest(
      op: op,
      payload: payload,
      packageId: 'pkg',
      generation: generation,
      cancel: cancel ?? CancellationToken.none,
      protocolMinor: minor,
    ),
  );

  Future<Map<String, Object?>> ok(String op, Map<String, Object?> payload, {int minor = 2}) async {
    final SourceOutcome<Map<String, Object?>> out = await call(op, payload, minor: minor);
    check(out.failureOrNull).isNull();
    return out.valueOrNull!;
  }

  Future<String> open({int minor = 2}) async =>
      (await ok('host.browser.open', const <String, Object?>{'sourceId': '1'}, minor: minor))['session']! as String;
}

void main() {
  group('version gating', () {
    test('a script error reaches a 1.2 worker as scriptError and a 1.1 worker as null', () async {
      final rig = _Rig();
      final String s2 = await rig.open();
      final Map<String, Object?> v2 = await rig.ok('host.browser.evaluate', <String, Object?>{
        'session': s2,
        'script': 'throw new Error("boom")',
      });
      check(v2).deepEquals(<String, Object?>{'result': 'null', 'scriptError': 'Error: boom'});
      final String s1 = await rig.open(minor: 1);
      final Map<String, Object?> v1 = await rig.ok('host.browser.evaluate', <String, Object?>{
        'session': s1,
        'script': 'throw new Error("boom")',
      }, minor: 1);
      check(v1).deepEquals(<String, Object?>{'result': 'null'});
    });
  });

  group('protocol 1.3: host.browser.show completion', () {
    Future<SourceOutcome<Map<String, Object?>>> show(
      _Rig rig,
      String session, {
      int minor = 3,
      CancellationToken? cancel,
    }) => rig.call('host.browser.show', <String, Object?>{'session': session}, minor: minor, cancel: cancel);

    Future<void> shown(_Rig rig) async {
      while (rig.port.shownInteractions == 0) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
    }

    test('the user closing the window answers outcome closed', () async {
      final rig = _Rig(hasDisplay: true, interactionTimeout: const Duration(seconds: 10));
      final String session = await rig.open(minor: 3);
      final Future<SourceOutcome<Map<String, Object?>>> pending = show(rig, session);
      await shown(rig);
      rig.port.closeInteraction();
      check((await pending).valueOrNull).isNotNull().deepEquals(<String, Object?>{'outcome': 'closed'});
    });

    test('a 1.2 worker gets the empty reply it always got', () async {
      final rig = _Rig(hasDisplay: true, interactionTimeout: const Duration(seconds: 10));
      final String session = await rig.open();
      final Future<SourceOutcome<Map<String, Object?>>> pending = show(rig, session, minor: 2);
      await shown(rig);
      rig.port.closeInteraction();
      check((await pending).valueOrNull).isNotNull().isEmpty();
    });

    test('endInteraction ends the show as completed, hides the window and leaves the session usable', () async {
      final rig = _Rig(hasDisplay: true, interactionTimeout: const Duration(seconds: 10));
      final String session = await rig.open(minor: 3);
      final Future<SourceOutcome<Map<String, Object?>>> pending = show(rig, session);
      await shown(rig);
      await rig.ok('host.browser.endInteraction', <String, Object?>{'session': session}, minor: 3);
      check((await pending).valueOrNull).isNotNull().deepEquals(<String, Object?>{'outcome': 'completed'});
      check(rig.port.shownInteractions).equals(0);
      check(
        (await rig.ok('host.browser.evaluate', <String, Object?>{
          'session': session,
          'script': '1 + 1',
        }, minor: 3))['result'],
      ).equals('2');
    });

    test('the interaction bound answers interaction-required', () async {
      final rig = _Rig(hasDisplay: true, interactionTimeout: const Duration(milliseconds: 100));
      final String session = await rig.open(minor: 3);
      check((await show(rig, session)).failureOrNull)
          .isA<InteractionRequiredFailure>()
          .has((InteractionRequiredFailure f) => f.message, 'message')
          .contains('not completed within');
      check(rig.port.shownInteractions).equals(0);
    });

    test('cancelling the operation answers cancelled', () async {
      final rig = _Rig(hasDisplay: true, interactionTimeout: const Duration(seconds: 10));
      final String session = await rig.open(minor: 3);
      final cancel = CancellationSource();
      final Future<SourceOutcome<Map<String, Object?>>> pending = show(rig, session, cancel: cancel.token);
      await shown(rig);
      cancel.cancel('deadline');
      check((await pending).failureOrNull).isA<CancelledFailure>();
    });

    test('endInteraction with nothing shown is cancelled, and needs 1.3', () async {
      final rig = _Rig(hasDisplay: true);
      final String session = await rig.open(minor: 3);
      check(
        (await rig.call('host.browser.endInteraction', <String, Object?>{'session': session}, minor: 3)).failureOrNull,
      ).isA<CancelledFailure>();
      check(
        (await rig.call('host.browser.endInteraction', <String, Object?>{'session': session})).failureOrNull,
      ).isA<ProtocolViolationFailure>();
    });

    test('without a display the show is interaction-required at once', () async {
      final rig = _Rig();
      final String session = await rig.open(minor: 3);
      check((await show(rig, session)).failureOrNull).isA<InteractionRequiredFailure>();
    });
  });
}
