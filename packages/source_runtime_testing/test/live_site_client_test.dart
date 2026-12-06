@TestOn('vm')
library;

import 'dart:async';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:source_runtime_testing/live_site_client.dart';
import 'package:test/test.dart';

void main() {
  final uri = Uri.https('weebcentral.com', '/fixture');

  test('an unexpected origin stops before contacting the transport', () async {
    final client = LiveSiteClient.withMock(MockClient((_) => fail('unexpected dispatch')), uri);
    addTearDown(client.close);
    await expectLater(client.get(Uri.https('different.invalid')), throwsStateError);
    await expectLater(client.get(uri), throwsStateError);
    expect(client.sent, 0);
  });

  test('opening a real transport requires explicit opt-in', () async {
    await expectLater(LiveSiteClient.open(uri), throwsStateError);
  }, skip: Platform.environment['MBC_LIVE_SOURCES'] == '1');

  test('parallel work waits for the first response and the full quiet period', () async {
    final firstResponse = Completer<http.Response>();
    final waiting = Completer<Duration>();
    final release = Completer<void>();
    var calls = 0;
    final client = LiveSiteClient.withMock(
      MockClient((request) async {
        expect(request.followRedirects, isFalse);
        return ++calls == 1 ? firstResponse.future : http.Response('', 200);
      }),
      uri,
      wait: (duration) {
        waiting.complete(duration);
        return release.future;
      },
    );
    addTearDown(client.close);
    final Future<http.Response> first = client.get(uri);
    final Future<http.Response> second = client.get(uri);
    await Future<void>.delayed(Duration.zero);
    expect(calls, 1);
    expect(waiting.isCompleted, isFalse);
    firstResponse.complete(http.Response('', 200));
    await first;
    expect(await waiting.future, const Duration(seconds: 15));
    expect(calls, 1);
    release.complete();
    await second;
    expect(calls, 2);
  });

  test('a second invocation observes the first reservation after the client closes', () async {
    final Directory cache = await Directory.systemTemp.createTemp('live-site-client-');
    addTearDown(() => cache.delete(recursive: true));
    (await LiveSiteClient.open(uri, cache: cache, transport: MockClient((_) async => http.Response('', 200)))).close();
    await expectLater(
      LiveSiteClient.open(uri, cache: cache, transport: MockClient((_) async => http.Response('', 200))),
      throwsStateError,
    );
    final stamp = File('${cache.path}/weebcentral.resume-after');
    await stamp.writeAsString(DateTime.utc(2001).toIso8601String());
    (await LiveSiteClient.open(uri, cache: cache, transport: MockClient((_) async => http.Response('', 200)))).close();
    await expectLater(
      LiveSiteClient.open(uri, cache: cache, transport: MockClient((_) async => http.Response('', 200))),
      throwsStateError,
    );
  });

  test('a server cooldown longer than an hour survives the run', () async {
    final Directory cache = await Directory.systemTemp.createTemp('live-retry-after-');
    addTearDown(() => cache.delete(recursive: true));
    final LiveSiteClient client = await LiveSiteClient.open(
      uri,
      cache: cache,
      transport: MockClient((_) async => http.Response('', 429, headers: {'retry-after': '7200'})),
    );
    addTearDown(client.close);
    final DateTime before = DateTime.now().toUtc();
    await expectLater(client.get(uri), throwsStateError);
    final DateTime resume = DateTime.parse(await File('${cache.path}/weebcentral.resume-after').readAsString());
    expect(resume.isBefore(before.add(const Duration(hours: 2))), isFalse);
  });

  for (final status in [302, 403, 429, 503]) {
    test('HTTP $status stops even work already queued', () async {
      final client = LiveSiteClient.withMock(MockClient((_) async => http.Response('', status)), uri);
      addTearDown(client.close);
      await Future.wait(List.generate(3, (_) => expectLater(client.get(uri), throwsStateError)));
      expect(client.sent, 1);
    });
  }

  test('request budget caps the entire run', () async {
    final client = LiveSiteClient.withMock(MockClient((_) async => http.Response('', 200)), uri, wait: (_) async {});
    addTearDown(client.close);
    for (var i = 0; i < 8; i++) {
      await client.get(uri);
    }
    await expectLater(client.get(uri), throwsStateError);
    expect(client.sent, 8);
  });
}
