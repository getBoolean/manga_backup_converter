@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:checks/checks.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:source_runtime/source_runtime.dart';
import 'package:test/scaffolding.dart';

void main() {
  late Directory temp;

  setUp(() => temp = Directory.systemTemp.createTempSync('capture_test'));
  tearDown(() => temp.deleteSync(recursive: true));

  /// Writes a synthetic capture directory with a GET and a POST exchange.
  Directory writeCapture({
    required String body,
    Set<String> volatile = const <String>{},
    Map<String, CapturedCookieValue> allowList = const <String, CapturedCookieValue>{},
    List<CapturedCookie> cookies = const <CapturedCookie>[],
  }) {
    final dir = Directory(p.join(temp.path, 'test', 'src'));
    Directory(p.join(dir.path, captureBodiesDirName)).createSync(recursive: true);
    final Uint8List bytes = Uint8List.fromList(utf8.encode(body));
    final String digest = sha256Hex(bytes);
    final String bodyFile = '$captureBodiesDirName/$digest.bin';
    File(p.join(dir.path, bodyFile)).writeAsBytesSync(bytes);
    final Uri getUrl = Uri.parse('https://source.test/search?q=onimai&ts=1&page=1');
    final Uri postUrl = Uri.parse('https://source.test/api');
    final manifest = CaptureManifest(
      ecosystem: 'test',
      source: 'src',
      recordedAt: DateTime.utc(2026, 11, 1),
      volatileQueryParameters: volatile,
      setCookieAllowList: allowList,
      exchanges: <CaptureExchange>[
        CaptureExchange(
          key: CaptureKey(method: 'GET', url: getUrl, volatile: volatile),
          status: 200,
          headers: const <String, String>{'content-type': 'text/html'},
          bodyFile: bodyFile,
          artifact: CaptureArtifact(sourceUrl: '$getUrl', sha256: digest, size: bytes.length, licence: 'test licence'),
          setCookies: cookies,
        ),
        CaptureExchange(
          key: CaptureKey.forRequest('POST', postUrl, utf8.encode('{"a":1}'), volatile: volatile),
          status: 200,
          headers: const <String, String>{'content-type': 'text/html'},
          bodyFile: bodyFile,
          artifact: CaptureArtifact(sourceUrl: '$postUrl', sha256: digest, size: bytes.length, licence: 'test licence'),
        ),
      ],
    );
    File(p.join(dir.path, captureManifestFileName)).writeAsStringSync(manifest.encode());
    return dir;
  }

  test('replay serves committed captures with query order ignored', () async {
    final Directory dir = writeCapture(body: '<html>ok</html>');
    final replay = ReplayHttpClient(loadCaptureSet(dir));
    final http.Response r = await replay.get(Uri.parse('https://source.test/search?page=1&ts=1&q=onimai'));
    check(r.body).equals('<html>ok</html>');
    final http.Response post = await replay.post(Uri.parse('https://source.test/api'), body: '{"a":1}');
    check(post.statusCode).equals(200);
    check(replay.misses).isEmpty();
  });

  test('replay fails any request without a capture and records the miss', () async {
    final Directory dir = writeCapture(body: 'x');
    final replay = ReplayHttpClient(loadCaptureSet(dir));
    await check(replay.get(Uri.parse('https://source.test/other'))).throws<CaptureMissException>();
    await check(replay.post(Uri.parse('https://source.test/api'), body: '{"a":2}')).throws<CaptureMissException>();
    check(replay.misses).length.equals(2);
  });

  test('volatile query parameters match by name only', () async {
    final Directory dir = writeCapture(body: 'x', volatile: <String>{'ts'});
    final replay = ReplayHttpClient(loadCaptureSet(dir));
    check((await replay.get(Uri.parse('https://source.test/search?q=onimai&ts=999&page=1'))).body).equals('x');
    await check(replay.get(Uri.parse('https://source.test/search?q=other&ts=1&page=1'))).throws<CaptureMissException>();
  });

  test('a body that no longer matches its recorded SHA-256 refuses to load', () {
    final Directory dir = writeCapture(body: 'original');
    final File body = Directory(p.join(dir.path, captureBodiesDirName)).listSync().whereType<File>().first;
    body.writeAsStringSync('changed');
    check(() => loadCaptureSet(dir)).throws<FormatException>();
  });

  test('committed Aidoku captures load and verify', () {
    for (final source in <String>['multi.mangadex', 'multi.mangafire']) {
      final Directory? dir = findCaptureDir('aidoku', source);
      check(because: 'fixtures/source_captures/aidoku/$source', dir).isNotNull();
      final CaptureSet set = loadCaptureSet(dir!);
      check(set.manifest.exchanges).isNotEmpty();
      for (final CaptureExchange e in set.manifest.exchanges) {
        check(e.artifact.licence).isNotEmpty();
        check(Uint8List.fromList(utf8.encode(e.artifact.sourceUrl))).isNotEmpty();
      }
    }
  });

  group('capture cookies and integrity', () {
    test('splits a joined Set-Cookie header without breaking Expires dates', () {
      final List<ParsedSetCookie> cookies = parseSetCookieHeader(
        'a=1; Path=/; Expires=Wed, 21 Oct 2026 07:28:00 GMT, b=2; Domain=x.test,c=3',
      );
      check(cookies.map((ParsedSetCookie c) => c.name)).deepEquals(<String>['a', 'b', 'c']);
      check(cookies[0]).equals((name: 'a', value: '1', path: '/', domain: null));
      check(cookies[1]).equals((name: 'b', value: '2', path: null, domain: 'x.test'));
      check(parseSetCookieHeader('novalue; Path=/')).isEmpty();
    });

    test('replay serves allow-listed cookies as a joined Set-Cookie header', () async {
      final Directory dir = writeCapture(
        body: '<html>ok</html>',
        allowList: const <String, CapturedCookieValue>{
          'mhub_access': CapturedCookieValue.redact,
          'consent': CapturedCookieValue.keep,
        },
        cookies: const <CapturedCookie>[
          CapturedCookie(
            name: 'mhub_access',
            value: CapturedCookie.redactedValue,
            path: '/',
            domain: 'mangahub.test',
            redacted: true,
          ),
          CapturedCookie(name: 'consent', value: 'yes', path: '/'),
        ],
      );
      final replay = ReplayHttpClient(loadCaptureSet(dir));
      final http.Response r = await replay.get(Uri.parse('https://source.test/search?q=onimai&ts=1&page=1'));
      check(r.headers['set-cookie'])
          .equals('mhub_access=redacted; Path=/; Domain=mangahub.test, consent=yes; Path=/');
    });

    test('a manifest cannot name a body outside bodies/<sha256>.bin (L5)', () {
      final Directory dir = findCaptureDir('aidoku', 'multi.mangadex')!;
      final json =
          jsonDecode(File(p.join(dir.path, captureManifestFileName)).readAsStringSync()) as Map<String, Object?>;
      final exchange = (json['exchanges']! as List<Object?>).first! as Map<String, Object?>;
      final response = exchange['response']! as Map<String, Object?>;
      final body = response['body']! as String;
      for (final bad in <String>['../$body', 'bodies/../$body', body.toUpperCase(), 'capture.json']) {
        response['body'] = bad;
        check(() => CaptureExchange.fromJson(exchange)).throws<FormatException>();
      }
    });

    test('every committed capture loads, verifies and re-encodes unchanged', () {
      final Directory root = findCaptureDir('aidoku', 'multi.mangadex')!.parent.parent;
      final dirs = <Directory>[
        for (final FileSystemEntity eco in root.listSync().whereType<Directory>())
          for (final FileSystemEntity src in (eco as Directory).listSync().whereType<Directory>())
            if (File(p.join(src.path, captureManifestFileName)).existsSync()) src as Directory,
      ];
      check(because: 'Aidoku, Paperback and Tachi captures', dirs.length).isGreaterOrEqual(9);
      for (final dir in dirs) {
        final CaptureSet set = loadCaptureSet(dir);
        check(because: dir.path, set.manifest.exchanges).isNotEmpty();
        final String text = File(p.join(dir.path, captureManifestFileName)).readAsStringSync();
        final committed = jsonDecode(text) as Map<String, Object?>;
        final reencoded = jsonDecode(set.manifest.encode()) as Map<String, Object?>;
        reencoded['recordedBy'] = committed['recordedBy'];
        check(
          because: dir.path,
          DateTime.parse(reencoded['recordedAt']! as String),
        ).equals(DateTime.parse(committed['recordedAt']! as String));
        reencoded['recordedAt'] = committed['recordedAt'];
        check(because: dir.path, reencoded).deepEquals(committed);
      }
    });
  });
}
