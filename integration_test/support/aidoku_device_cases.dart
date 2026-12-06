// Shared Aidoku device-qualification cases (U13 Android, U18 iOS).
//
// Both platforms run the same Aidoku host in the app process (one WASM worker
// isolate per source) and verify the same three pinned .aix qualification
// artifacts against committed captures plus synthetic trap/crash/rate-limit
// probes. Platform entry points register their native-library check (and iOS
// lifecycle cases) alongside [registerAidokuQualificationCases].

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:aidoku_plugin_loader/source_adapter.dart';
import 'package:aidoku_plugin_loader/testing.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:source_runtime/source_runtime.dart';

const Duration aidokuNoHang = Duration(seconds: 60);

const ArtifactProfile aidokuQualificationProfile = ArtifactProfile(
  producer: 'aidoku-aix',
  converterVersion: '1',
  hostCompatibility: '1',
);

/// One qualification source: its pinned artifact, replayed captures, the
/// fixed query and the hit to fetch.
final class AidokuQualification {
  const AidokuQualification(
    this.sourceId,
    this.aix,
    this.version, {
    this.mangaId,
    this.defaults,
  });

  final String sourceId;
  final String aix;
  final String version;

  /// Hit to fetch; the first hit when null (as the capture run did).
  final String? mangaId;
  final Map<String, dynamic>? defaults;
}

const List<AidokuQualification> aidokuQualificationSources =
    <AidokuQualification>[
      AidokuQualification(
        'multi.mangadex',
        'multi.mangadex-v12.aix',
        '12',
        mangaId: 'ed996855-70de-449f-bba2-e8e24224c14d',
        // Same seeded login default as the desktop tests and the capture run.
        defaults: <String, dynamic>{
          'login': <int>[2, 0x7B, 0x7D],
        },
      ),
      AidokuQualification('en.weebcentral', 'en.weebcentral-v6.aix', '6'),
      AidokuQualification('multi.mangafire', 'multi.mangafire-v8.aix', '8'),
    ];

/// A client that fails every request: synthetic modules must not touch the
/// network, and nothing may fall through to a real client.
final http.Client aidokuNoNetworkClient = MockClient(
  (http.Request r) async => throw StateError('unexpected request ${r.url}'),
);

/// Delays every replayed response so a call is still in flight when the
/// test cancels or backgrounds it.
final class AidokuSlowClient extends http.BaseClient {
  AidokuSlowClient(this._inner, this.delay);
  final http.Client _inner;
  final Duration delay;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    await Future<void>.delayed(delay);
    return _inner.send(request);
  }
}

/// Holds every replayed response until [release] completes, so a call is
/// certainly in flight when the app is backgrounded by hand.
final class AidokuHeldClient extends http.BaseClient {
  AidokuHeldClient(this._inner);
  final http.Client _inner;
  final Completer<void> release = Completer<void>();
  int held = 0;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    held++;
    await release.future;
    return _inner.send(request);
  }
}

/// Answers the header probe. Stamps each request synchronously on entry to
/// `send`, which the host calls right after the rate limiter records the
/// request (`MockClient` would stamp only after reading the body
/// asynchronously, which drifts under load).
final class AidokuProbeServer extends http.BaseClient {
  final List<DateTime> sent = <DateTime>[];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    sent.add(DateTime.now());
    return Future<http.StreamedResponse>.value(
      http.StreamedResponse(
        Stream<List<int>>.value(utf8.encode('ok')),
        200,
        request: request,
        headers: <String, String>{'X-Probe': 'value-${sent.length}'},
      ),
    );
  }
}

final class AidokuSyntheticArtifact implements VerifiedArtifact {
  AidokuSyntheticArtifact(this.bytes);
  final Uint8List bytes;

  @override
  ArtifactBinding get binding =>
      const ArtifactBinding(sha256: 'synthetic', kind: 'aix', version: '1');

  @override
  Future<Uint8List> readVerified() async => bytes;
}

/// Registers the shared Aidoku device qualification cases (cases 2 through 6).
void registerAidokuQualificationCases({
  required ReplayHttpClient Function(String sourceId) replayFor,
  required Future<ArtifactLease> Function(AidokuQualification q) admit,
  required SourceProvider Function(
    http.Client client, {
    AidokuDefaultsMapper? defaultsFor,
  })
  register,
  required void Function(String scenario, Map<String, Object?> data) receipt,
  required String htmlBackendLabel,
}) {
  final printed = <String>[];

  Future<T> capturePrints<T>(Future<T> Function() body) => runZoned(
    body,
    zoneSpecification: ZoneSpecification(
      print: (Zone self, ZoneDelegate parent, Zone zone, String line) {
        printed.add(line);
        parent.print(zone, line);
      },
    ),
  );

  setUp(printed.clear);

  for (final AidokuQualification q in aidokuQualificationSources) {
    testWidgets(
      '2. ${q.sourceId}: search, details and chapters from replayed captures',
      (_) async {
        final ReplayHttpClient replay = replayFor(q.sourceId);
        final SourceProvider provider = register(
          replay,
          defaultsFor: q.defaults == null
              ? null
              : (_) => <String, dynamic>{
                  for (final MapEntry<String, dynamic> e in q.defaults!.entries)
                    e.key: e.value is List<int>
                        ? Uint8List.fromList(e.value as List<int>)
                        : e.value,
                },
        );
        final ArtifactLease lease = await admit(q);
        final settings = SettingsSnapshot();
        final watch = Stopwatch()..start();
        final SourcePackage package = await capturePrints(
          () async =>
              (await provider
                      .openPackage(lease, settings)
                      .timeout(aidokuNoHang))
                  .valueOrNull!,
        );
        final int openMs = watch.elapsedMilliseconds;
        try {
          final SourceSession session = package.sessions.single;
          expect(session.identity.sourceId, q.sourceId);
          expect(session.identity.artifact, lease.binding);

          watch.reset();
          final SourceOutcome<SearchPage> searched = await capturePrints(
            () => session
                .search(const SearchRequest(query: 'Onimai'))
                .timeout(aidokuNoHang),
          );
          final int searchMs = watch.elapsedMilliseconds;
          final SearchPage page = searched.valueOrNull!;
          expect(page.hits, isNotEmpty);
          expect(page.warnings, isEmpty, reason: 'host warnings during search');
          final SearchHit hit = q.mangaId == null
              ? page.hits.first
              : page.hits.firstWhere(
                  (SearchHit h) => h.ref.mangaId == q.mangaId,
                );
          expect(hit.title, isNotEmpty);

          watch.reset();
          final SourceOutcome<MangaSnapshot> fetched = await capturePrints(
            () => session.fetchManga(hit.ref).timeout(aidokuNoHang),
          );
          final int detailsMs = watch.elapsedMilliseconds;
          final MangaSnapshot snapshot = fetched.valueOrNull!;
          expect(snapshot.metadata.title, isNotEmpty);
          expect(snapshot.chapters, isNotEmpty);

          expect(
            replay.misses,
            isEmpty,
            reason: 'requests without a committed capture',
          );
          expect(
            printed.where((String l) => l.contains('HTML parser unavailable')),
            isEmpty,
            reason:
                'the $htmlBackendLabel HTML backend must load in the WASM isolate',
          );
          receipt('source', <String, Object?>{
            'sourceId': q.sourceId,
            'artifact': q.aix,
            'artifactSha256': lease.binding.sha256,
            'hits': page.hits.length,
            'title': snapshot.metadata.title,
            'chapters': snapshot.chapters.length,
            'requestsServed': replay.served.length,
            'replayMisses': replay.misses.length,
            'hostWarnings': page.warnings.length,
            'openMs': openMs,
            'searchMs': searchMs,
            'detailsMs': detailsMs,
          });
        } finally {
          await package.close();
          lease.release();
        }
      },
    );
  }

  testWidgets(
    '3. cancelling an in-flight call answers at once; the session stays usable',
    (_) async {
      final ReplayHttpClient replay = replayFor('multi.mangadex');
      final SourceProvider provider = register(
        AidokuSlowClient(replay, const Duration(seconds: 2)),
        defaultsFor: (_) => <String, dynamic>{
          'login': Uint8List.fromList(<int>[2, 0x7B, 0x7D]),
        },
      );
      final ArtifactLease lease = await admit(aidokuQualificationSources.first);
      final SourcePackage package = (await provider.openPackage(
        lease,
        SettingsSnapshot(),
      )).valueOrNull!;
      try {
        final SourceSession session = package.sessions.single;
        final cancel = CancellationSource();
        final watch = Stopwatch()..start();
        final Future<SourceOutcome<SearchPage>> pending = session.search(
          const SearchRequest(query: 'Onimai'),
          cancel: cancel.token,
        );
        await Future<void>.delayed(const Duration(milliseconds: 300));
        cancel.cancel('user');
        final SourceOutcome<SearchPage> cancelled = await pending.timeout(
          aidokuNoHang,
        );
        final int cancelMs = watch.elapsedMilliseconds;
        expect(cancelled.failureOrNull, isA<CancelledFailure>());
        expect(
          cancelMs,
          lessThan(2000),
          reason: 'answered before the delayed response arrived',
        );

        // The plugin call finishes in the background; the next call waits for it.
        final SourceOutcome<SearchPage> next = await session
            .search(const SearchRequest(query: 'Onimai'))
            .timeout(aidokuNoHang);
        expect(next.valueOrNull?.hits, isNotEmpty);
        expect(replay.misses, isEmpty);
        receipt('cancel-in-flight', <String, Object?>{
          'failure': cancelled.failureOrNull!.code,
          'answeredAfterMs': cancelMs,
          'nextCallHits': next.valueOrNull!.hits.length,
        });
      } finally {
        await package.close();
        lease.release();
      }
    },
  );

  Future<SourceSession> openSynthetic(Uint8List aix, http.Client client) async {
    final SourcePackage package =
        (await register(
              client,
            ).openPackage(AidokuSyntheticArtifact(aix), SettingsSnapshot()))
            .valueOrNull!;
    addTearDown(package.close);
    return package.sessions.single;
  }

  testWidgets(
    '4. a WASM trap is a typed source error and the session survives',
    (_) async {
      final SourceSession session = await openSynthetic(
        SyntheticAix.trapInSearch(),
        aidokuNoNetworkClient,
      );
      final codes = <String>[];
      for (var i = 0; i < 2; i++) {
        final SourceFailure? failure =
            (await session
                    .search(const SearchRequest(query: 'x'))
                    .timeout(aidokuNoHang))
                .failureOrNull;
        expect(failure, isA<SourceErrorFailure>());
        expect(failure!.message, contains('unreachable'));
        codes.add(failure.code);
      }
      receipt('wasm-trap', <String, Object?>{'failures': codes});
    },
  );

  testWidgets(
    '5. isolate death fails calls with a typed failure, never a port.first hang',
    (_) async {
      final SourceSession session = await openSynthetic(
        SyntheticAix.trapInStart(),
        aidokuNoNetworkClient,
      );
      final codes = <String>[];
      final watch = Stopwatch()..start();
      for (var i = 0; i < 2; i++) {
        final SourceFailure? failure =
            (await session
                    .search(const SearchRequest(query: 'x'))
                    .timeout(aidokuNoHang))
                .failureOrNull;
        expect(failure, isA<RuntimeUnavailableFailure>());
        codes.add(failure!.code);
      }
      receipt('isolate-death', <String, Object?>{
        'failures': codes,
        'elapsedMs': watch.elapsedMilliseconds,
      });
    },
  );

  testWidgets('6. response headers and rate limiting behave as on desktop', (
    _,
  ) async {
    final client = AidokuProbeServer();
    final List<DateTime> sent = client.sent;
    final SourceSession session = await capturePrints(
      () => openSynthetic(SyntheticAix.headerProbe(), client),
    );
    const calls = 5;
    for (var i = 0; i < calls; i++) {
      await capturePrints(
        () => session
            .search(const SearchRequest(query: 'x'))
            .timeout(aidokuNoHang),
      );
    }
    await Future<void>.delayed(const Duration(milliseconds: 300));
    final List<String> values = printed
        .where((String l) => l.startsWith('[wasm] [aidoku] '))
        .map(
          (String l) =>
              l.split('\n').first.substring('[wasm] [aidoku] '.length),
        )
        .toList();
    expect(values, <String>[for (var i = 1; i <= calls; i++) 'value-$i']);
    expect(sent, hasLength(calls));
    final gaps = <int>[
      for (var i = SyntheticAix.probePermits; i < calls; i++)
        sent[i].difference(sent[i - SyntheticAix.probePermits]).inMilliseconds,
    ];
    for (final gap in gaps) {
      expect(
        gap,
        greaterThanOrEqualTo(SyntheticAix.probePeriodSeconds * 1000 - 20),
      );
    }
    receipt('headers-rate-limit', <String, Object?>{
      'headerValues': values,
      'rateLimit':
          '${SyntheticAix.probePermits}/${SyntheticAix.probePeriodSeconds}s',
      'windowGapsMs': gaps,
    });
  });
}
