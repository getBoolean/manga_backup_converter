// Shared loopback HTTP server and browser consistency assertions for mobile
// BrowserPort device suites (U10 iOS WKWebView, U12 Android WebView).
//
// Nothing leaves the device: two loopback HttpServers provide a primary origin
// and a distinct cross-origin frame origin for origin-rule tests.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:paperback_plugin_loader/paperback_plugin_loader.dart';
import 'package:source_runtime/source_runtime.dart';

/// Pages mobile browser device suites load: one origin on port A, a second
/// origin on port B (cross-origin frames). Nothing leaves the device.
final class MobileBrowserTestServer {
  MobileBrowserTestServer._(this._a, this._b) {
    for (final s in <HttpServer>[_a, _b]) {
      // dart:io sends X-Frame-Options: SAMEORIGIN by default, which would
      // keep the cross-origin frame from loading at all.
      s.defaultResponseHeaders.clear();
      s.listen(_serve);
    }
  }

  static Future<MobileBrowserTestServer> start() async =>
      MobileBrowserTestServer._(
        await HttpServer.bind(InternetAddress.loopbackIPv4, 0),
        await HttpServer.bind(InternetAddress.loopbackIPv4, 0),
      );

  final HttpServer _a;
  final HttpServer _b;
  final List<Completer<void>> _held = <Completer<void>>[];

  /// Request headers of the last request per path (lower-case names).
  final Map<String, Map<String, String>> lastHeaders =
      <String, Map<String, String>>{};
  bool _released = false;

  Uri url(String path) => Uri.parse('http://127.0.0.1:${_a.port}$path');

  Uri otherOrigin(String path) => Uri.parse('http://127.0.0.1:${_b.port}$path');

  /// A port nothing listens on.
  Future<Uri> closedPortUrl() async {
    final HttpServer s = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final int port = s.port;
    await s.close(force: true);
    return Uri.parse('http://127.0.0.1:$port/gone');
  }

  /// Answers every held request, and every later one until [hold].
  void release() {
    _released = true;
    for (final Completer<void> c in _held) {
      if (!c.isCompleted) c.complete();
    }
    _held.clear();
  }

  /// Holds `/held` requests again.
  void hold() => _released = false;

  static const String _frameScript = '''
<script>
window.addEventListener('message', function (e) {
  var d = e.data;
  if (!d || typeof d.name !== 'string') return;
  try { window[d.name].postMessage(d.msg); } catch (x) {}
  parent.postMessage('posted', '*');
});
</script>''';

  /// Defines `crossOriginFramePost` in the page: asks the child frame to
  /// post until it acknowledges (it may still be starting), and settles
  /// `true` once it has made the call, or `false` after 5 s.
  static const String crossOriginHelper = '''
window.crossOriginFramePost = function (name, msg) {
  return new Promise(function (resolve) {
    var done = false;
    window.addEventListener('message', function h(e) {
      if (e.data === 'posted' && !done) { done = true; window.removeEventListener('message', h); resolve(true); }
    });
    var tries = 0;
    (function send() {
      if (done) return;
      if (tries++ > 50) { done = true; resolve(false); return; }
      var f = document.querySelector('iframe');
      if (f && f.contentWindow) f.contentWindow.postMessage({name: name, msg: msg}, '*');
      setTimeout(send, 100);
    })();
  });
};''';

  Future<void> _serve(HttpRequest request) async {
    final HttpResponse r = request.response;
    final String path = request.uri.path;
    final headers = <String, String>{};
    request.headers.forEach(
      (String name, List<String> values) =>
          headers[name.toLowerCase()] = values.join(', '),
    );
    lastHeaders[path] = headers;
    final String body = await utf8.decoder.bind(request).join();
    void html(String text, {int status = 200}) {
      r.statusCode = status;
      r.headers.contentType = ContentType.html;
      r.write(text);
    }

    switch (path) {
      case '/page':
        html(
          '<html><head><title>contract</title></head><body>contract</body></html>',
        );
      case '/to-file':
        r.statusCode = 302;
        r.headers.set('location', 'file:///etc/passwd');
      case '/framed':
        html(
          '<html><head><title>framed</title><script>$crossOriginHelper</script></head><body>'
          '<iframe src="${otherOrigin('/frame')}"></iframe></body></html>',
        );
      case '/same-framed':
        html(
          '<html><head><title>framed</title></head><body><iframe src="/frame"></iframe></body></html>',
        );
      case '/frame':
        html(
          '<html><head><title>frame</title>$_frameScript</head><body>frame</body></html>',
        );
      case '/echo':
        r.headers.set('access-control-allow-origin', '*');
        r.headers.contentType = ContentType.text;
        r.write('${request.method} $body');
      case '/held':
        if (!_released) {
          final c = Completer<void>();
          _held.add(c);
          await c.future;
        }
        r.headers.set('access-control-allow-origin', '*');
        r.headers.contentType = ContentType.text;
        r.write('released');
      case '/set-cookie':
        r.headers.set('set-cookie', 'srv=from-server; Path=/');
        html(
          '<html><head><title>cookie</title></head><body>cookie</body></html>',
        );
      case '/echo-cookie':
        r.headers.contentType = ContentType.text;
        r.write(request.headers.value('cookie') ?? '');
      case '/bytes':
        r.headers.contentType = ContentType.binary;
        r.headers.set('access-control-allow-origin', '*');
        r.add(List<int>.generate(256, (int i) => i));
      case '/utf8':
        r.headers.contentType = ContentType('text', 'html', charset: 'utf-8');
        r.write(
          '<html><head><title>Onimai — お兄ちゃんはおしまい！</title></head><body>ÄÖÜ 漢字 🙂</body></html>',
        );
      case '/cf':
        // A Cloudflare-style interstitial (title marker), cleared only once
        // the visitor holds cf_clearance.
        if ((request.headers.value('cookie') ?? '').contains('cf_clearance=')) {
          html(
            '<html><head><title>cleared</title></head><body>cleared</body></html>',
          );
        } else {
          html(
            '<html><head><title>Just a moment...</title></head><body> '
            '<script src="/cdn-cgi/challenge-platform/h/b/orchestrate/x.js"></script></body></html>',
            status: 403,
          );
        }
      case '/missing':
        html('<html><head><title>missing</title></head></html>', status: 404);
      default:
        html('<html></html>', status: 404);
    }
    await r.close();
  }

  Future<void> close() async {
    release();
    await _a.close(force: true);
    await _b.close(force: true);
  }
}

SourceIdentity mobileBrowserSource(
  String packagePrefix,
  String id, {
  String ecosystem = 'paperback',
}) => SourceIdentity(
  ecosystem: ecosystem,
  packageId: '$packagePrefix.$id',
  sourceId: id,
  artifact: const ArtifactBinding(sha256: '00', kind: 'test', version: '1'),
);

Future<void> waitUntil(
  FutureOr<bool> Function() condition,
  String what, {
  Duration bound = const Duration(seconds: 15),
  Duration poll = const Duration(milliseconds: 50),
}) async {
  final DateTime deadline = DateTime.now().add(bound);
  while (!await condition()) {
    if (DateTime.now().isAfter(deadline)) fail('Timed out waiting for $what');
    await Future<void>.delayed(poll);
  }
}

/// Shared consistency check across mobile [BrowserPort] implementations:
/// user agent, language, server/port cookies per source, 256-byte binary
/// fetch, and UTF-8 titles/messages.
Future<Map<String, Object?>> verifyMobileBrowserConsistency({
  required MobileBrowserTestServer server,
  required BrowserSession a,
  required BrowserSession b,
  required String updatedUserAgent,
  Future<String?> Function()? checkInitialUserAgent,
  bool checkLoadDataUtf8 = false,
}) async {
  expect(
    await a.loadUrl(server.url('/page')),
    isA<BrowserCompleted<BrowserPage>>(),
  );
  if (checkInitialUserAgent != null) {
    expect(await checkInitialUserAgent(), paperbackDefaultUserAgent);
  } else {
    expect(
      jsonDecode((await a.evaluate('navigator.userAgent')).valueOrNull!),
      paperbackDefaultUserAgent,
    );
  }
  expect(
    server.lastHeaders['/page']!['user-agent'],
    paperbackDefaultUserAgent,
  );
  await a.setUserAgent(updatedUserAgent);
  expect(
    await a.loadUrl(server.url('/page')),
    isA<BrowserCompleted<BrowserPage>>(),
  );
  expect(server.lastHeaders['/page']!['user-agent'], updatedUserAgent);

  final navLanguage = jsonDecode(
    (await a.evaluate('navigator.language')).valueOrNull!,
  ) as String;
  final String acceptLanguage =
      server.lastHeaders['/page']!['accept-language'] ?? '';
  expect(
    acceptLanguage.toLowerCase(),
    startsWith(navLanguage.toLowerCase().split('-').first),
  );

  expect(
    await a.loadUrl(server.url('/set-cookie')),
    isA<BrowserCompleted<BrowserPage>>(),
  );
  await a.setCookie(
    server.url('/'),
    const BrowserCookie(name: 'port', value: 'set-by-port'),
  );
  final names = <String>[
    for (final BrowserCookie c in (await a.getCookies(
      server.url('/page'),
    )).valueOrNull!)
      c.name,
  ];
  expect(names, containsAll(<String>['srv', 'port']));
  final seen = jsonDecode(
    (await a.evaluate(
      'fetch("/echo-cookie").then(function (r) { return r.text(); })',
    )).valueOrNull!,
  ) as String;
  expect(
    seen,
    allOf(contains('srv=from-server'), contains('port=set-by-port')),
  );
  expect((await b.getCookies(server.url('/page'))).valueOrNull, isEmpty);

  final b64 = jsonDecode(
    (await a.evaluate(
      'fetch("/bytes").then(function (r) { return r.arrayBuffer(); }).then(function (buf) {'
      ' var s = ""; new Uint8Array(buf).forEach(function (x) { s += String.fromCharCode(x); }); return btoa(s); })',
    )).valueOrNull!,
  ) as String;
  expect(base64.decode(b64), List<int>.generate(256, (int i) => i));

  expect(
    await a.loadUrl(server.url('/utf8')),
    isA<BrowserCompleted<BrowserPage>>(),
  );
  expect(
    jsonDecode((await a.evaluate('document.title')).valueOrNull!),
    'Onimai — お兄ちゃんはおしまい！',
  );
  if (checkLoadDataUtf8) {
    expect(
      jsonDecode((await a.evaluate('document.body.textContent')).valueOrNull!),
      'ÄÖÜ 漢字 🙂',
    );
  }
  final utf = <String>[];
  await a.setMessageHandler('bridge', utf.add);
  await a.evaluate(BrowserMessageChannel.postScript('bridge', 'ÄÖÜ 漢字 🙂'));
  await waitUntil(() => utf.isNotEmpty, 'the UTF-8 message');
  expect(utf.single, 'ÄÖÜ 漢字 🙂');
  if (checkLoadDataUtf8) {
    await a.loadData(
      '<html><body>データ ✓</body></html>',
      baseUrl: Uri.parse('https://example.org/'),
    );
    expect(
      jsonDecode((await a.evaluate('document.body.textContent')).valueOrNull!),
      'データ ✓',
    );
  }

  return <String, Object?>{
    'navigatorLanguage': navLanguage,
    'acceptLanguage': acceptLanguage,
    'cookieNames': names,
  };
}
