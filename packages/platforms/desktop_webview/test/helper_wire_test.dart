// The client's side of the helper protocol, without a WebView: the requests
// DesktopBrowserPort writes and the events it reads, recorded as the golden
// vectors `fixtures/wire_vectors/helper_protocol.json` that the Rust helper's
// tests decode (`helper/src/wire.rs`). Regenerate with
// `UPDATE_WIRE_VECTORS=1 flutter test packages/platforms/desktop_webview/test/helper_wire_test.dart`.
@TestOn('vm')
library;

import 'dart:async';
import 'dart:io';

import 'package:checks/checks.dart';
import 'package:desktop_webview/desktop_webview.dart';
import 'package:source_runtime/source_contracts.dart';
import 'package:source_runtime_testing/wire_vectors.dart';
import 'package:test/scaffolding.dart';

import 'support/fake_helper.dart';

const SourceIdentity _source = SourceIdentity(
  ecosystem: 'test',
  packageId: 'test.package',
  sourceId: 'source-1',
  artifact: ArtifactBinding(sha256: '00', kind: 'test', version: '1'),
);

DesktopBrowserPort _port(FakeHelper helper, {List<String>? log}) => DesktopBrowserPort(
  DesktopWebViewConfig(
    helperExecutable: File('fake-helper'),
    dataRoot: Directory.systemTemp,
    startupTimeout: const Duration(seconds: 5),
    shutdownGrace: const Duration(seconds: 5),
    offline: true,
    launcher: helper.launch,
    onLog: log?.add,
    wipeRetry: const Duration(seconds: 3),
  ),
);

Future<DesktopBrowserSession> _open(DesktopBrowserPort port, {String? userAgent}) async {
  final BrowserOutcome<BrowserSession> o = await port.openSession(
    BrowserSessionRequest(source: _source, generation: 1, userAgent: userAgent),
  );
  check(o).isA<BrowserCompleted<BrowserSession>>();
  return o.valueOrNull! as DesktopBrowserSession;
}

Future<void> _settle() => Future<void>.delayed(const Duration(milliseconds: 20));

final List<({String name, Map<String, Object?> frame})> _events = <({String name, Map<String, Object?> frame})>[
  (name: 'ready', frame: FakeHelper.readyFrame()),
  (name: 'fatal', frame: <String, Object?>{'ev': 'fatal', 'code': 'runtime-missing', 'message': 'no WebView2 runtime'}),
  (
    name: 'message',
    frame: <String, Object?>{'ev': 'message', 'session': 's1', 'name': 'ipc', 'message': '{"done":true}'},
  ),
  (
    name: 'interactionEnded closed',
    frame: <String, Object?>{'ev': 'interactionEnded', 'session': 's1', 'reason': 'closed'},
  ),
  (
    name: 'interactionEnded session-closed',
    frame: <String, Object?>{'ev': 'interactionEnded', 'session': 's1', 'reason': 'session-closed'},
  ),
  (name: 'protocolError', frame: <String, Object?>{'ev': 'protocolError', 'message': 'frame exceeds 16777216 bytes'}),
];

Map<String, Object?> _event(String name) => _events.firstWhere((e) => e.name == name).frame;

String _commandName(Map<String, Object?> r) => switch (r) {
  {'op': 'channel', 'enabled': false} => 'channel disabled',
  {'op': final String op} => op,
  _ => throw StateError('request without op: $r'),
};

void main() {
  test('a refused open reports openSession whatever operation the helper names', () async {
    final helper = FakeHelper(
      reply: (Map<String, Object?> r) => r['op'] == 'open'
          ? const FakeHelperError('capability-unavailable', 'engine refused', operation: 'nativeOpen')
          : null,
    );
    final DesktopBrowserPort port = _port(helper);
    addTearDown(port.dispose);
    final BrowserOutcome<BrowserSession> o = await port.openSession(
      const BrowserSessionRequest(source: _source, generation: 1),
    );
    check(o)
        .isA<BrowserCapabilityUnavailable<BrowserSession>>()
        .has((o) => o.operation, 'operation')
        .equals('openSession');
  });

  test('records every request the port writes as the helper golden vectors', () async {
    final helper = FakeHelper(
      reply: (Map<String, Object?> r) => r['op'] == 'load' && '${r['url']}'.contains('slow') ? fakeHelperNoReply : null,
    );
    final DesktopBrowserPort port = _port(helper);
    check(await port.wipeAllSourceData()).isA<BrowserCompleted<void>>();
    final DesktopBrowserSession s = await _open(port, userAgent: 'TestAgent/1.0');
    check(
      await s.loadUrl(
        Uri.parse('https://example.test/page'),
        headers: const <String, String>{'Referer': 'https://example.test/'},
      ),
    ).isA<BrowserCompleted<BrowserPage>>();
    check(await s.loadData('<p>x</p>', baseUrl: Uri.parse('https://example.test/base')))
        .isA<BrowserCompleted<BrowserPage>>();
    final cancel = CancellationSource();
    final Future<BrowserOutcome<BrowserPage>> slow = s.loadUrl(
      Uri.parse('https://example.test/slow'),
      cancel: cancel.token,
    );
    await _settle();
    cancel.cancel('test');
    check(await slow).isA<BrowserCancelled<BrowserPage>>();
    await _settle();
    check(await s.evaluate('document.title'))
        .isA<BrowserCompleted<String>>()
        .has((o) => o.value, 'value')
        .equals('"fake"');
    final messages = <String>[];
    check(await s.setMessageHandler('ipc', messages.add)).isA<BrowserCompleted<void>>();

    helper.emit(_event('message'));
    await _settle();
    check(messages).deepEquals(<String>['{"done":true}']);

    final List<BrowserCookie> cookies = (await s.getCookies(Uri.parse('https://example.test/'))).valueOrNull!;
    check(cookies.single.name).equals('a');
    check(
      await s.setCookie(
        Uri.parse('https://example.test/'),
        BrowserCookie(
          name: 'cf_clearance',
          value: 'v',
          domain: 'example.test',
          path: '/',
          expires: DateTime.utc(2030),
          secure: true,
          httpOnly: true,
        ),
      ),
    ).isA<BrowserCompleted<void>>();
    check(await s.setUserAgent('Other/2.0')).isA<BrowserCompleted<void>>();
    final Future<BrowserOutcome<void>> shown = s.showForInteraction(timeout: const Duration(seconds: 5));
    await _settle();
    helper.emit(_event('interactionEnded closed'));
    check(await shown).isA<BrowserCompleted<void>>();
    check(await s.hide()).isA<BrowserCompleted<void>>();
    check(await s.setMessageHandler('ipc', null)).isA<BrowserCompleted<void>>();
    check(await s.close()).isA<BrowserCompleted<void>>();
    await port.dispose();

    final commands = <Map<String, Object?>>[
      for (final Map<String, Object?> r in helper.requests) <String, Object?>{'name': _commandName(r), 'frame': r},
    ];
    await checkWireVectors('helper_protocol.json', <String, Object?>{
      'comment':
          'Written by packages/platforms/desktop_webview/test/helper_wire_test.dart from what DesktopBrowserPort sends and '
          'reads; decoded by packages/platforms/desktop_webview/helper/src/wire.rs. See README.md for the rules.',
      'constants': <String, Object?>{
        'helperMaxFrameBytes': helperMaxFrameBytes,
        'helperProtocolVersion': helperProtocolVersion,
      },
      'commands': commands,
      'events': <Object?>[
        for (final e in _events) <String, Object?>{'name': e.name, 'frame': e.frame},
      ],
    });
  });

  test('reads the remaining helper events as the vectors describe them', () async {
    final helper = FakeHelper();
    final port = DesktopBrowserPort(
      DesktopWebViewConfig(
        helperExecutable: File('fake-helper'),
        dataRoot: Directory.systemTemp,
        startupTimeout: const Duration(seconds: 5),
        shutdownGrace: const Duration(seconds: 5),
        launcher: helper.launch,
      ),
    );
    addTearDown(port.dispose);
    final DesktopBrowserSession s = await _open(port);
    check(port.helperInfo!)
      ..has((i) => i.engine, 'engine').equals('webview2')
      ..has((i) => i.pid, 'pid').equals(4242);
    final Future<BrowserOutcome<void>> shown = s.showForInteraction(timeout: const Duration(seconds: 5));
    await _settle();
    helper.emit(_event('interactionEnded session-closed'));
    check(await shown).isA<BrowserCancelled<void>>();
  });
}
