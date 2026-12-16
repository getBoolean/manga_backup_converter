import 'dart:convert';
import 'dart:io';

import 'package:checks/checks.dart';
import 'package:http/http.dart' as http;
import 'package:mangabackupconverter_cli/src/commands/web_server.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  test('health, CORS, static SPA fallback, and job error paths work cleanly', () async {
    final Directory tmp = Directory.systemTemp.createTempSync('mbc_serve_test_');
    final webDir = Directory(p.join(tmp.path, 'web'))..createSync();
    File(p.join(webDir.path, 'index.html')).writeAsStringSync('<html><body>mbc-web</body></html>');

    final ConversionWebServer server = await ConversionWebServer.start(
      WebServerConfig(
        port: 0,
        webDirectory: webDir,
        corsOrigin: 'https://example.test',
        dataDirectory: Directory(p.join(tmp.path, 'data')),
      ),
    );
    final client = http.Client();
    final base = 'http://${server.address}:${server.port}';
    try {
      // 1. Health endpoint + CORS header
      final http.Response health = await client.get(Uri.parse('$base/api/v1/health'));
      check(health.statusCode).equals(200);
      check(health.headers['access-control-allow-origin']).equals('https://example.test');
      final healthJson = jsonDecode(health.body) as Map<String, Object?>;
      check(healthJson['ok']).equals(true);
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
}
