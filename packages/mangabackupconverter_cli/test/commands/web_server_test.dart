import 'dart:convert';
import 'dart:io';

import 'package:checks/checks.dart';
import 'package:http/http.dart' as http;
import 'package:mangabackupconverter_cli/src/commands/server_challenge_browser_port.dart';
import 'package:mangabackupconverter_cli/src/commands/web_server.dart';
import 'package:path/path.dart' as p;
import 'package:source_runtime/source_contracts.dart';
import 'package:test/test.dart';

void main() {
  test('Relic server serves health, CORS, static SPA fallback, and job error paths', () async {
    final Directory tmp = Directory.systemTemp.createTempSync('mbc_serve_test_');
    final webDir = Directory(p.join(tmp.path, 'web'))..createSync();
    File(p.join(webDir.path, 'index.html')).writeAsStringSync('<html><body>mbc-web</body></html>');

    final ConversionWebServer server = await ConversionWebServer.start(
      WebServerConfig(
        port: 0,
        webDirectory: webDir,
        corsOrigin: 'https://example.test',
        vncUrl: 'http://localhost:6080/vnc.html',
        dataDirectory: Directory(p.join(tmp.path, 'data')),
      ),
    );
    final client = http.Client();
    final base = 'http://${server.address}:${server.port}';
    try {
      // 1. Health endpoint + CORS header + vncUrl
      final http.Response health = await client.get(Uri.parse('$base/api/v1/health'));
      check(health.statusCode).equals(200);
      check(health.headers['access-control-allow-origin']).equals('https://example.test');
      final healthJson = jsonDecode(health.body) as Map<String, Object?>;
      check(healthJson['ok']).equals(true);
      check(healthJson['vncUrl']).equals('http://localhost:6080/vnc.html');
      final runtimes = healthJson['runtimes']! as Map<String, Object?>;
      check(runtimes['aidoku']).equals(true);
      check(runtimes['paperback']).equals(true);

      // 2. Static web asset & SPA fallback
      final http.Response index = await client.get(Uri.parse('$base/'));
      check(index.statusCode).equals(200);
      check(index.body).contains('mbc-web');
      final http.Response spa = await client.get(Uri.parse('$base/convert/step-2'));
      check(spa.statusCode).equals(200);
      check(spa.body).contains('mbc-web');

      // 3. Unknown job -> 404
      final http.Response missing = await client.get(Uri.parse('$base/api/v1/conversions/does-not-exist'));
      check(missing.statusCode).equals(404);

      // 4. Invalid conversion payload -> 400
      final http.Response bad = await client.post(
        Uri.parse('$base/api/v1/conversions'),
        headers: const <String, String>{'content-type': 'application/json'},
        body: jsonEncode(<String, Object?>{'sourceFormat': 'mihon'}),
      );
      check(bad.statusCode).equals(400);
    } finally {
      client.close();
      await server.close();
      tmp.deleteSync(recursive: true);
    }
  });

  test('ServerChallengeBrowserPort bridges Cloudflare cookie/UA handoff and cancellation', () async {
    final inner = _FakeBrowserPort();
    final opened = <PendingBrowserChallenge>[];
    final closed = <String>[];
    final port = ServerChallengeBrowserPort(
      inner: inner,
      vncUrl: 'http://localhost:6080/vnc.html',
      onChallengeOpened: opened.add,
      onChallengeClosed: closed.add,
    );

    final BrowserOutcome<BrowserSession> sRes = await port.openSession(
      const BrowserSessionRequest(
        source: SourceIdentity(
          ecosystem: 'tachi',
          packageId: 'pkg.cf',
          sourceId: 'src.cf',
          artifact: ArtifactBinding(
            sha256: '0000000000000000000000000000000000000000000000000000000000000000',
            kind: 'jar',
            version: '1.0',
          ),
        ),
        generation: 1,
        userAgent: 'Initial-UA/1.0',
      ),
    );
    final BrowserSession session = sRes.valueOrNull!;
    final Uri target = Uri.parse('https://mangafire.to/home');
    await session.loadUrl(target);

    // 1. Challenge opens and completes when client submits cf_clearance + UA.
    final Future<BrowserOutcome<void>> pending = session.showForInteraction(
      timeout: const Duration(seconds: 10),
    );
    check(opened.length).equals(1);
    final PendingBrowserChallenge ch = opened.single;
    check(ch.url).equals('https://mangafire.to/home');
    check(ch.userAgent).equals('Initial-UA/1.0');
    check(ch.vncUrl).equals('http://localhost:6080/vnc.html');

    final bool resolved = await port.resolveChallenge(
      ch.id,
      const ChallengeResolution(
        userAgent: 'Solved-UA/2.0',
        cookies: <BrowserCookie>[
          BrowserCookie(name: 'cf_clearance', value: 'token-123', domain: 'mangafire.to'),
        ],
      ),
    );
    check(resolved).isTrue();
    check(await pending).isA<BrowserCompleted<void>>();
    check(closed).deepEquals(<String>[ch.id]);
    check(inner.lastSession!.userAgent).equals('Solved-UA/2.0');
    check(inner.lastSession!.cookies.single.name).equals('cf_clearance');
    check(inner.lastSession!.cookies.single.value).equals('token-123');

    // 2. Cancelling a challenge settles as BrowserCancelled.
    final Future<BrowserOutcome<void>> cancelled = session.showForInteraction(
      timeout: const Duration(seconds: 10),
    );
    final String secondId = opened.last.id;
    await port.resolveChallenge(secondId, const ChallengeResolution(cancelled: true));
    check(await cancelled).isA<BrowserCancelled<void>>();
  });
}

final class _FakeBrowserPort implements BrowserPort {
  _FakeBrowserSession? lastSession;

  @override
  Future<BrowserOutcome<BrowserSession>> openSession(
    BrowserSessionRequest request, {
    CancellationToken? cancel,
  }) async {
    final s = _FakeBrowserSession(request);
    lastSession = s;
    return BrowserCompleted<BrowserSession>(s);
  }

  @override
  Future<void> fence(int validFrom) async {}

  @override
  Future<BrowserOutcome<void>> wipeAllSourceData() async => const BrowserCompleted<void>(null);
}

final class _FakeBrowserSession implements BrowserSession {
  _FakeBrowserSession(BrowserSessionRequest request)
    : source = request.source,
      generation = request.generation,
      userAgent = request.userAgent;

  @override
  final String id = 'fake-1';
  @override
  final SourceIdentity source;
  @override
  final int generation;

  String? userAgent;
  final List<BrowserCookie> cookies = <BrowserCookie>[];

  @override
  Future<BrowserOutcome<BrowserPage>> loadUrl(
    Uri url, {
    Map<String, String> headers = const <String, String>{},
    CancellationToken? cancel,
  }) async => BrowserCompleted<BrowserPage>(BrowserPage(finalUrl: url, statusCode: 200));

  @override
  Future<BrowserOutcome<BrowserPage>> loadData(
    String html, {
    required Uri baseUrl,
    CancellationToken? cancel,
  }) async => BrowserCompleted<BrowserPage>(BrowserPage(finalUrl: baseUrl));

  @override
  Future<BrowserOutcome<String>> evaluate(
    String script, {
    CancellationToken? cancel,
  }) async => const BrowserCompleted<String>('null');

  @override
  Future<BrowserOutcome<void>> setMessageHandler(
    String name,
    void Function(String message)? handler,
  ) async => const BrowserCompleted<void>(null);

  @override
  Future<BrowserOutcome<List<BrowserCookie>>> getCookies(
    Uri url, {
    CancellationToken? cancel,
  }) async => BrowserCompleted<List<BrowserCookie>>(cookies);

  @override
  Future<BrowserOutcome<void>> setCookie(
    Uri url,
    BrowserCookie cookie, {
    CancellationToken? cancel,
  }) async {
    cookies.add(cookie);
    return const BrowserCompleted<void>(null);
  }

  @override
  Future<BrowserOutcome<void>> setUserAgent(
    String userAgent, {
    CancellationToken? cancel,
  }) async {
    this.userAgent = userAgent;
    return const BrowserCompleted<void>(null);
  }

  @override
  Future<BrowserOutcome<void>> showForInteraction({
    required Duration timeout,
    CancellationToken? cancel,
  }) async => const BrowserInteractionRequired<void>('headless');

  @override
  Future<BrowserOutcome<void>> close() async => const BrowserCompleted<void>(null);
}
