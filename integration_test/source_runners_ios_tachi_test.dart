// U9 qualification of the local iOS Tachi runtime (KTD11, KTD12, KTD23; AE7, AE8; R13, R14, R18).
//
// Runs inside the app on the iOS Simulator (and, later, a physical iPhone):
//
//   tools/tachi-source-runner/ios/scripts/stage_runtime.sh iphonesimulator --test
//   flutter test integration_test/source_runners_ios_tachi_test.dart -d <udid>
//
// Every source request is replayed from the committed captures under
// fixtures/source_captures/tachi in fail-closed mode: nothing reaches a server.
// Each case prints one `U9_RECEIPT {json}` line and the whole run is also in
// `binding.reportData`. Receipts carry `evidenceClass`, which is `simulator`
// unless the run is on a device.
import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:source_runtime/source_runtime.dart';
import 'package:source_runtime_ios/source_runtime_ios.dart';

const String _keiyoushiSigner =
    '9add655a78e96c4ec7a53ef89dccb557cb5d767489fac5e785d671a5a75d4da2';

/// One AE7 qualification source.
final class _Qualification {
  const _Qualification(
    this.dir,
    this.artifactStem,
    this.querySourceId,
  );

  final String dir;
  final String artifactStem;
  final String querySourceId;
}

const List<_Qualification> _sources = <_Qualification>[
  _Qualification(
    'all.mangadex',
    'tachiyomi-all.mangadex-v1.6.4',
    '2499283573021220255',
  ),
  _Qualification(
    'en.weebcentral',
    'tachiyomi-en.weebcentral-v1.6.27',
    '2131019126180322627',
  ),
  _Qualification(
    'all.mangafire',
    'tachiyomi-all.mangafire-v1.6.38',
    '6084907896154116083',
  ),
];

const String _query = 'Onimai';

void main() {
  final IntegrationTestWidgetsFlutterBinding binding =
      IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  final logs = <String>[];
  final platformMessages = <String>[];
  late BundledRuntime bundle;
  late IosJvmRuntime runtime;
  late Directory work;
  late ArtifactCache cache;
  late int baselineGlobalRefs;
  late String testSigner;
  late _IosTachiHarness qualification;

  String data(String rel) => '${bundle.testData}/$rel';

  Uint8List artifact(_Qualification q, String kind) =>
      File(data('${q.dir}/${q.artifactStem}.$kind')).readAsBytesSync();

  List<String> expectedSourceIds(_Qualification q) {
    final entry = jsonDecode(
      File(data('${q.dir}/index-entry.json')).readAsStringSync(),
    ) as Map<String, Object?>;
    return <String>[
      for (final Object? s in entry['sources']! as List<Object?>)
        (s! as Map<String, Object?>)['id']! as String,
    ]..sort();
  }

  String packageIdOf(_Qualification q) {
    final entry = jsonDecode(
      File(data('${q.dir}/index-entry.json')).readAsStringSync(),
    ) as Map<String, Object?>;
    return entry['packageName']! as String;
  }

  String versionOf(_Qualification q) {
    final entry = jsonDecode(
      File(data('${q.dir}/index-entry.json')).readAsStringSync(),
    ) as Map<String, Object?>;
    return entry['versionName']! as String;
  }

  _IosTachiHarness backend({
    required Duration native,
    required Duration dart,
    List<String> replay = const <String>[],
    List<String> hang = const <String>[],
    BrowserPort? browser,
    String label = 'b',
  }) => _IosTachiHarness(
    IosTachiBackend(
      runtime: runtime,
      config: IosTachiConfig(
        limits: SupervisorLimits(
          maxConcurrentPackages: 2,
          operationDeadline: dart,
          cancelGrace: const Duration(seconds: 5),
          interactionTimeout: const Duration(seconds: 30),
          shutdownGrace: const Duration(seconds: 10),
        ),
        nativeDeadline: native,
        stateRoot: Directory('${work.path}/state-$label')
          ..createSync(recursive: true),
        replay: replay,
        replayHang: hang,
      ),
    ).scope(
      browserPort: browser,
      onLog: (String line) {
        logs.add(line);
        // ignore: avoid_print
        print('U9_LOG $line');
      },
    ),
    cache,
  );

  setUpAll(() async {
    bundle = BundledRuntime.prepare();
    expect(
      bundle.classPath,
      isNotEmpty,
      reason: 'stage the payload with stage_runtime.sh <sdk> --test',
    );
    expect(
      bundle.testData,
      isNotNull,
      reason: 'stage the payload with stage_runtime.sh <sdk> --test',
    );
    work = Directory.systemTemp.createTempSync('u9-');
    cache = ArtifactCache(Directory('${work.path}/cache'));
    testSigner = File(bundle.fixtures['test-signer.txt']!)
        .readAsStringSync()
        .trim();
    runtime = await IosJvmRuntime.start(
      javaHome: bundle.javaHome,
      options: bundle.productionOptions(tempDirectory: work.path),
    );
    baselineGlobalRefs = runtime.globalRefCount;
    // Record every platform message the app sends while sources run; the
    // source runtime must not use any.
    binding.defaultBinaryMessenger.allMessagesHandler =
        (String channel, MessageHandler? handler, ByteData? message) {
          platformMessages.add(channel);
          return binding.defaultBinaryMessenger.delegate.send(channel, message);
        };
    qualification = backend(
      native: const Duration(minutes: 9),
      dart: const Duration(minutes: 10),
      replay: <String>[for (final _Qualification q in _sources) data(q.dir)],
      label: 'qual',
    );
  });

  tearDownAll(() async {
    binding.defaultBinaryMessenger.allMessagesHandler = null;
    await qualification.close();
  });

  test('the worker runs in the single VM: interpreter only, iOS platform hooks, no Dart thread attached', () async {
    final SourceOutcome<WorkerSupervisor> started = await qualification
        .worker();
    expect(started.failureOrNull, isNull);
    final WorkerSupervisor supervisor = started.valueOrNull!;
    final HandshakeResponse hs = supervisor.handshake!;
    expect(runtime.createdVmCount(), 1);
    expect(runtime.callingThreadAttached(), isFalse);
    expect(hs.protocolVersion, 1);
    expect(hs.capabilities.apiFamilies, contains('tachi-1.6'));
  });

  // AE7: both artifact paths, exact int64 source IDs, search/details/chapters from captures.
  final results = <String, String>{};
  for (final _Qualification q in _sources) {
    for (final kind in <String>['jar', 'apk']) {
      test(
        'AE7 ${q.dir} from the ${kind == 'jar' ? 'repository JAR' : 'APK converted on the device'}',
        () async {
          final trust = ArtifactTrustAnchor(
            signerFingerprints: const <String>[_keiyoushiSigner],
          );
          final SourceOutcome<_PreparedArtifact> prepared = await qualification
              .prepare(
                packageId: packageIdOf(q),
                bytes: artifact(q, kind),
                kind: kind,
                version: versionOf(q),
                trust: trust,
              );
          expect(prepared.failureOrNull, isNull);
          final _PreparedArtifact a = prepared.valueOrNull!;
          final SourceOutcome<SourcePackage> opened = await qualification
              .openPackage(a, SettingsSnapshot());
          expect(opened.failureOrNull, isNull);
          final SourcePackage package = opened.valueOrNull!;
          try {
            final ids = <String>[
              for (final SourceSession s in package.sessions)
                s.identity.sourceId,
            ]..sort();
            expect(
              ids,
              expectedSourceIds(q),
              reason: 'exact int64 source identities',
            );
            for (final id in ids) {
              expect(BigInt.parse(id).toString(), id);
              expect(BigInt.parse(id).bitLength, lessThanOrEqualTo(63));
            }
            final SourceSession session = package.sessions.firstWhere(
              (SourceSession s) => s.identity.sourceId == q.querySourceId,
            );
            final SourceOutcome<SearchPage> searched = await session.search(
              const SearchRequest(query: _query),
            );
            expect(searched.failureOrNull, isNull);
            final SearchPage page = searched.valueOrNull!;
            expect(page.hits, isNotEmpty);
            final SearchHit hit = page.hits.firstWhere(
              (SearchHit h) =>
                  h.title.toLowerCase().contains(_query.toLowerCase()),
              orElse: () => page.hits.first,
            );
            final SourceOutcome<MangaSnapshot> fetched = await session
                .fetchManga(hit.ref);
            expect(fetched.failureOrNull, isNull);
            final MangaSnapshot snapshot = fetched.valueOrNull!;
            expect(snapshot.ref.mangaId, hit.ref.mangaId);
            expect(snapshot.chapters, isNotEmpty);
            // Rehydrate from the durable reference alone (no live handle).
            final SourceOutcome<MangaSnapshot> rehydrated = await session
                .fetchManga(hit.ref.withHandle(null));
            expect(
              rehydrated.valueOrNull?.chapters.length,
              snapshot.chapters.length,
            );
            final String canonical = jsonEncode(<Object?>[
              <String>[for (final SearchHit h in page.hits) h.title],
              snapshot.metadata.toJson(),
              <Object?>[
                for (final NativeChapter c in snapshot.chapters) c.toJson(),
              ],
            ]);
            results['${q.dir}/$kind'] = canonical;
          } finally {
            await package.close();
          }
          if (kind == 'apk') {
            expect(
              results['${q.dir}/apk'],
              results['${q.dir}/jar'],
              reason: 'JAR and converted APK disagree',
            );
          }
        },
        timeout: const Timeout(Duration(minutes: 20)),
      );
    }
  }

  test('no source request missed the committed captures', () {
    expect(logs.where((String l) => l.contains('capture miss')), isEmpty);
  });

  group('KTD5 tamper refusal', () {
    final trust = ArtifactTrustAnchor(
      signerFingerprints: const <String>[_keiyoushiSigner],
    );
    const q = _Qualification(
      'en.weebcentral',
      'tachiyomi-en.weebcentral-v1.6.27',
      '',
    );

    Future<SourceFailure?> prepareFailure(Uint8List bytes, String kind) async {
      final SourceOutcome<_PreparedArtifact> r = await qualification.prepare(
        packageId: packageIdOf(q),
        bytes: bytes,
        kind: kind,
        version: versionOf(q),
        trust: trust,
      );
      r.valueOrNull?.lease.release();
      return r.failureOrNull;
    }

    test(
      'a JAR with one modified class fails verification before loading',
      () async {
        final Uint8List jar = _rewriteZip(
          artifact(q, 'jar'),
          modify: (ArchiveFile f) {
            if (!f.name.endsWith('.class')) return false;
            final bytes = Uint8List.fromList(f.readBytes()!);
            bytes[bytes.length ~/ 2] ^= 0x01;
            return bytes;
          },
        );
        final SourceFailure? f = await prepareFailure(jar, 'jar');
        expect(f, isA<ArtifactIncompatibleFailure>());
      },
    );

    test(
      'a JAR with an appended unsigned class fails verification before loading',
      () async {
        final Uint8List jar = _rewriteZip(
          artifact(q, 'jar'),
          add: <String, Uint8List>{
            'eu/kanade/tachiyomi/extension/en/weebcentral/Injected.class':
                _minimalClass(),
          },
        );
        final SourceFailure? f = await prepareFailure(jar, 'jar');
        expect(f, isA<ArtifactIncompatibleFailure>());
        expect(f!.message, contains('not covered by the signature'));
      },
    );

    test('a tampered APK fails verification before conversion', () async {
      final Uint8List apk = _rewriteZip(
        artifact(q, 'apk'),
        modify: (ArchiveFile f) {
          if (f.name != 'classes.dex') return false;
          final bytes = Uint8List.fromList(f.readBytes()!);
          bytes[bytes.length - 9] ^= 0x01;
          return bytes;
        },
      );
      final SourceFailure? f = await prepareFailure(apk, 'apk');
      expect(f, isA<ArtifactIncompatibleFailure>());
      expect(f!.message, contains('APK signature'));
    });

    test('an APK signed by another key is refused', () async {
      final SourceFailure? f = await qualification
          .prepare(
            packageId: packageIdOf(q),
            bytes: artifact(q, 'apk'),
            kind: 'apk',
            version: versionOf(q),
            trust: ArtifactTrustAnchor(
              signerFingerprints: <String>[testSigner],
            ),
          )
          .then((SourceOutcome<_PreparedArtifact> r) => r.failureOrNull);
      expect(f, isA<ArtifactIncompatibleFailure>());
    });

    test(
      'a cached converted JAR is re-verified by digest before loading',
      () async {
        final SourceOutcome<_PreparedArtifact> prepared = await qualification
            .prepare(
              packageId: packageIdOf(q),
              bytes: artifact(q, 'apk'),
              kind: 'apk',
              version: versionOf(q),
              trust: trust,
            );
        final _PreparedArtifact a = prepared.valueOrNull!;
        final String path = await a.lease.verifiedPath();
        final file = File(path);
        final Uint8List original = file.readAsBytesSync();
        file.writeAsBytesSync(
          Uint8List.fromList(original)..[original.length ~/ 2] ^= 0x01,
        );
        final SourceOutcome<SourcePackage> opened = await qualification
            .openPackage(a, SettingsSnapshot());
        expect(opened.failureOrNull, isA<ArtifactIncompatibleFailure>());
        file.writeAsBytesSync(original);
      },
    );
  });

  group('AE8 native deadlines', () {
    const native = Duration(milliseconds: 1500);
    late _IosTachiHarness ae8;
    late _PreparedArtifact busy;
    late SourceSession session;
    late SourcePackage package;

    setUpAll(() async {
      final trust = ArtifactTrustAnchor(
        signerFingerprints: <String>[testSigner],
      );
      final SourceOutcome<_PreparedArtifact> prepared = await qualification
          .prepare(
            packageId: 'fixture.busy',
            bytes: File(bundle.fixtures['fixture-busy-signed.jar']!)
                .readAsBytesSync(),
            kind: 'jar',
            version: '1',
            trust: trust,
          );
      expect(prepared.failureOrNull, isNull);
      busy = prepared.valueOrNull!;
      ae8 = backend(
        native: native,
        dart: const Duration(seconds: 8),
        replay: <String>[data('all.mangadex')],
        hang: const <String>['hang.test'],
        label: 'ae8',
      );
      final SourceOutcome<SourcePackage> opened = await ae8.openPackage(
        busy,
        SettingsSnapshot(),
      );
      expect(opened.failureOrNull, isNull);
      package = opened.valueOrNull!;
      session = package.sessions.single;
    });

    tearDownAll(() async {
      await package.close();
      await ae8.close();
    });

    Future<String> count() async =>
        (await session.search(const SearchRequest(query: 'count')))
            .valueOrNull!
            .hits
            .single
            .title;

    for (final query in <String>['busy', 'catch', 'regex', 'hang']) {
      test('"$query" stops at its native deadline and stays stopped', () async {
        final int generation = ae8.supervisor!.generation;
        final int armedBefore = InVmWorkerProcess.armedDeadlines;
        final sw = Stopwatch()..start();
        final SourceOutcome<SearchPage> r = await session.search(
          SearchRequest(query: query),
        );
        final int elapsed = sw.elapsedMilliseconds;
        expect(r.failureOrNull, isA<TimeoutFailure>(), reason: '$r');
        // Settled by the worker's native deadline: no Dart deadline, no restart.
        expect(elapsed, lessThan(4000));
        expect(ae8.supervisor!.generation, generation);
        final String c1 = await count();
        await Future<void>.delayed(const Duration(milliseconds: 500));
        final String c2 = await count();
        expect(c2, c1, reason: 'the loop kept running after its deadline');
        expect(InVmWorkerProcess.armedDeadlines, armedBefore);
      });
    }

    test(
      'a delayed browser callback is bounded by the native deadline',
      () async {
        final SourceOutcome<_PreparedArtifact> prepared = await qualification
            .prepare(
              packageId: 'fixture.webview',
              bytes: File(bundle.fixtures['fixture-webview-signed.jar']!)
                  .readAsBytesSync(),
              kind: 'jar',
              version: '1',
              trust: ArtifactTrustAnchor(
                signerFingerprints: <String>[testSigner],
              ),
            );
        final _PreparedArtifact webview = prepared.valueOrNull!;
        final port = _TestBrowserPort(neverOpen: true);
        final _IosTachiHarness b = backend(
          native: native,
          dart: const Duration(seconds: 8),
          browser: port,
          label: 'wv1',
        );
        try {
          final SourcePackage p = (await b.openPackage(
            webview,
            SettingsSnapshot(),
          )).valueOrNull!;
          final sw = Stopwatch()..start();
          final SourceOutcome<SearchPage> r = await p.sessions.single.search(
            const SearchRequest(query: 'solved'),
          );
          final int elapsed = sw.elapsedMilliseconds;
          expect(r.failureOrNull, isA<TimeoutFailure>(), reason: '$r');
          expect(elapsed, lessThan(4000));
          expect(b.supervisor!.generation, 1);
          await p.close();
        } finally {
          await b.close();
        }
      },
    );

    test('a throwing script reaches the source as Android evaluateJavascript null (androidCompatible)', () async {
      final SourceOutcome<_PreparedArtifact> prepared = await qualification
          .prepare(
            packageId: 'fixture.webview',
            bytes: File(bundle.fixtures['fixture-webview-signed.jar']!)
                .readAsBytesSync(),
            kind: 'jar',
            version: '1',
            trust: ArtifactTrustAnchor(
              signerFingerprints: <String>[testSigner],
            ),
          );
      final port = _TestBrowserPort();
      final _IosTachiHarness b = backend(
        native: const Duration(seconds: 20),
        dart: const Duration(seconds: 30),
        browser: port,
        label: 'wv2',
      );
      try {
        final SourcePackage p = (await b.openPackage(
          prepared.valueOrNull!,
          SettingsSnapshot(),
        )).valueOrNull!;
        final SourceOutcome<SearchPage> r = await p.sessions.single.search(
          const SearchRequest(query: 'evalthrow'),
        );
        expect(r.failureOrNull, isNull);
        final String title = r.valueOrNull!.hits.single.title;
        expect(title, 'no-glue:eval=null');
        await p.close();
      } finally {
        await b.close();
      }
    });

    test('R18: an extension cannot load native code', () async {
      final int images = IosJvmRuntime.loadedImageCount;
      final SourceOutcome<SearchPage> r = await session.search(
        const SearchRequest(query: 'native'),
      );
      expect(r.failureOrNull, isNull);
      final String title = r.valueOrNull!.hits.single.title;
      // --illegal-native-access=deny refuses JNI and foreign library loads
      // from unnamed modules first (IllegalCallerException); the baked
      // java.base guard (UnsatisfiedLinkError) stands behind it.
      final attempts = <String, String>{
        for (final String part in title.split(';'))
          part.split('=').first: part.split('=').last,
      };
      expect(attempts.keys, <String>[
        'loadLibrary',
        'load',
        'reflective',
        'foreign',
      ]);
      for (final String outcome in attempts.values) {
        expect(
          outcome,
          anyOf('IllegalCallerException', 'UnsatisfiedLinkError'),
        );
      }
      expect(IosJvmRuntime.loadedImageCount, images);
    });
  });

  test('session and package closure never destroy the VM; references return to baseline', () async {
    final trust = ArtifactTrustAnchor(
      signerFingerprints: const <String>[_keiyoushiSigner],
    );
    const q = _Qualification(
      'all.mangadex',
      'tachiyomi-all.mangadex-v1.6.4',
      '2499283573021220255',
    );
    final _PreparedArtifact first = (await qualification.prepare(
      packageId: packageIdOf(q),
      bytes: artifact(q, 'jar'),
      kind: 'jar',
      version: versionOf(q),
      trust: trust,
    )).valueOrNull!;
    final String path = await first.lease.verifiedPath();
    first.lease.release();
    for (var i = 0; i < 5; i++) {
      final _PreparedArtifact a = (await qualification.prepare(
        packageId: packageIdOf(q),
        bytes: artifact(q, 'jar'),
        kind: 'jar',
        version: versionOf(q),
        trust: trust,
      )).valueOrNull!;
      expect(
        await a.lease.verifiedPath(),
        path,
        reason: 'cached by KTD5 identity',
      );
      final SourcePackage p = (await qualification.openPackage(
        a,
        SettingsSnapshot(),
      )).valueOrNull!;
      final SourceSession s = p.sessions.firstWhere(
        (SourceSession s) => s.identity.sourceId == q.querySourceId,
      );
      expect(
        (await s.search(const SearchRequest(query: _query))).failureOrNull,
        isNull,
      );
      await p.close();
    }
    expect(runtime.createdVmCount(), 1);
    expect(runtime.globalRefCount, baselineGlobalRefs);
    expect(InVmWorkerProcess.armedDeadlines, 0);
    // A closed backend leaves the VM serving the next one.
    final _IosTachiHarness again = backend(
      native: const Duration(minutes: 2),
      dart: const Duration(minutes: 3),
      replay: <String>[data(q.dir)],
      label: 'again',
    );
    final _PreparedArtifact a = (await again.prepare(
      packageId: packageIdOf(q),
      bytes: artifact(q, 'jar'),
      kind: 'jar',
      version: versionOf(q),
      trust: trust,
    )).valueOrNull!;
    final SourcePackage p = (await again.openPackage(
      a,
      SettingsSnapshot(),
    )).valueOrNull!;
    final SourceSession s = p.sessions.firstWhere(
      (SourceSession s) => s.identity.sourceId == q.querySourceId,
    );
    expect(
      (await s.search(const SearchRequest(query: _query))).failureOrNull,
      isNull,
    );
    await p.close();
    await again.close();
    expect(runtime.createdVmCount(), 1);
    expect(runtime.globalRefCount, baselineGlobalRefs);
  });

  test('no platform channel carried any source operation', () {
    // Only the Flutter engine's own system channels may appear.
    expect(
      platformMessages.where((String c) => !c.startsWith('flutter/')),
      isEmpty,
    );
  });
}

/// A WebKit-like test port: script errors reported, no interception. With
/// [neverOpen], opening a session never completes unless cancelled (the
/// delayed browser callback case).
final class _TestBrowserPort implements BrowserPort {
  _TestBrowserPort({this.neverOpen = false});

  final bool neverOpen;
  int opens = 0;
  int cancelled = 0;
  final List<String> evaluations = <String>[];

  @override
  Future<BrowserOutcome<void>> wipeAllSourceData() async =>
      const BrowserCompleted<void>(null);

  @override
  Future<void> fence(int generation) async {}

  @override
  Future<BrowserOutcome<BrowserSession>> openSession(
    BrowserSessionRequest request, {
    CancellationToken? cancel,
  }) async {
    opens++;
    if (neverOpen) {
      await (cancel ?? CancellationToken.none).whenCancelled;
      cancelled++;
      return const BrowserCancelled<BrowserSession>('cancelled while opening');
    }
    return BrowserCompleted<BrowserSession>(_TestSession(this, request));
  }
}

final class _TestSession implements BrowserSession {
  _TestSession(this._port, BrowserSessionRequest request)
    : source = request.source,
      generation = request.generation;

  final _TestBrowserPort _port;

  @override
  final SourceIdentity source;

  @override
  final int generation;

  @override
  String get id => 'test-session';

  @override
  Future<BrowserOutcome<BrowserPage>> loadUrl(
    Uri url, {
    Map<String, String> headers = const <String, String>{},
    CancellationToken? cancel,
  }) async => BrowserCompleted<BrowserPage>(
    BrowserPage(finalUrl: url, statusCode: 200),
  );

  @override
  Future<BrowserOutcome<BrowserPage>> loadData(
    String html, {
    required Uri baseUrl,
    CancellationToken? cancel,
  }) async => BrowserCompleted<BrowserPage>(
    BrowserPage(finalUrl: baseUrl, statusCode: 200),
  );

  @override
  Future<BrowserOutcome<String>> evaluate(
    String script, {
    CancellationToken? cancel,
  }) async {
    _port.evaluations.add(script);
    return script.contains('throw')
        ? const BrowserScriptError<String>('Error: boom')
        : const BrowserCompleted<String>('null');
  }

  @override
  Future<BrowserOutcome<void>> setMessageHandler(
    String name,
    void Function(String message)? handler,
  ) async => const BrowserCompleted<void>(null);

  @override
  Future<BrowserOutcome<List<BrowserCookie>>> getCookies(
    Uri url, {
    CancellationToken? cancel,
  }) async => const BrowserCompleted<List<BrowserCookie>>(<BrowserCookie>[]);

  @override
  Future<BrowserOutcome<void>> setCookie(
    Uri url,
    BrowserCookie cookie, {
    CancellationToken? cancel,
  }) async => const BrowserCompleted<void>(null);

  @override
  Future<BrowserOutcome<void>> setUserAgent(
    String userAgent, {
    CancellationToken? cancel,
  }) async => const BrowserCompleted<void>(null);

  @override
  Future<BrowserOutcome<void>> showForInteraction({
    required Duration timeout,
    CancellationToken? cancel,
  }) async =>
      const BrowserInteractionRequired<void>('test port has no display');

  @override
  Future<BrowserOutcome<void>> close() async =>
      const BrowserCompleted<void>(null);
}

/// The smallest valid class file (`public class Injected`), for the
/// appended-entry tamper case. Its content is irrelevant: verification must
/// refuse the JAR before anything is loaded.
Uint8List _minimalClass() => Uint8List.fromList(<int>[
  0xCA, 0xFE, 0xBA, 0xBE, 0x00, 0x00, 0x00, 0x41, // magic, version 65
  0x00, 0x05, // constant pool count
  0x07, 0x00, 0x02, // #1 Class #2
  0x01, 0x00, 0x08, ...'Injected'.codeUnits, // #2 Utf8
  0x07, 0x00, 0x04, // #3 Class #4
  0x01, 0x00, 0x10, ...'java/lang/Object'.codeUnits, // #4 Utf8
  0x00, 0x21, 0x00, 0x01, 0x00, 0x03, // flags, this, super
  0x00,
  0x00,
  0x00,
  0x00,
  0x00,
  0x00,
  0x00,
  0x00, // interfaces, fields, methods, attributes
]);

/// Rewrites a signed JAR/APK for the tamper cases, preserving signature files
/// while modifying one entry or appending unsigned entries.
Uint8List _rewriteZip(
  Uint8List bytes, {
  Object Function(ArchiveFile f)? modify,
  Map<String, Uint8List> add = const <String, Uint8List>{},
}) {
  final Archive input = ZipDecoder().decodeBytes(bytes);
  final out = Archive();
  var modified = false;
  for (final ArchiveFile f in input.files) {
    if (!f.isFile) continue;
    var data = Uint8List.fromList(f.readBytes()!);
    if (!modified && modify != null) {
      final Object res = modify(f);
      if (res is Uint8List) {
        data = res;
        modified = true;
      }
    }
    out.addFile(ArchiveFile.noCompress(f.name, data.length, data));
  }
  for (final MapEntry<String, Uint8List> e in add.entries) {
    out.addFile(ArchiveFile.noCompress(e.key, e.value.length, e.value));
  }
  return Uint8List.fromList(ZipEncoder().encode(out));
}

const ArtifactProfile _downloadProfile = ArtifactProfile(
  producer: 'tachi-download',
  converterVersion: '1',
  hostCompatibility: 'unprepared',
);

final class _PreparedArtifact {
  _PreparedArtifact({required this.packageId, required this.lease});

  final String packageId;
  final ArtifactLease lease;
  ArtifactBinding get binding => lease.binding;
}

final class _IosTachiHarness {
  _IosTachiHarness(this._scope, this._cache);

  final ConversionRuntimeScope _scope;
  final ArtifactCache _cache;
  final Map<String, _HarnessPackage> _packages = <String, _HarnessPackage>{};

  Future<SourceOutcome<WorkerSupervisor>> worker() => _scope.worker();
  WorkerSupervisor? get supervisor => _scope.supervisor;

  Future<SourceOutcome<_PreparedArtifact>> prepare({
    required String packageId,
    required Uint8List bytes,
    required String kind,
    required String version,
    required ArtifactTrustAnchor trust,
  }) => worker().andThen((WorkerSupervisor supervisor) async {
    final ArtifactLease raw = await _cache.admit(
      bytes,
      binding: ArtifactBinding(
        sha256: sha256.convert(bytes).toString(),
        kind: kind,
        version: version,
      ),
      profile: _downloadProfile,
      verifier: (Uint8List b, ArtifactBinding binding) {},
    );
    try {
      final SourceOutcome<ArtifactLease> prepared = await supervisor
          .prepareArtifact(
            packageId: packageId,
            input: raw,
            trust: trust,
            cache: _cache,
            hostCompatibility: iosTachiHostCompatibility,
          );
      return prepared.map(
        (ArtifactLease lease) =>
            _PreparedArtifact(packageId: packageId, lease: lease),
      );
    } finally {
      raw.release();
    }
  });

  Future<SourceOutcome<SourcePackage>> openPackage(
    _PreparedArtifact artifact,
    SettingsSnapshot settings,
  ) async {
    await _packages.remove(artifact.packageId)?.close();
    return worker().andThen(
      (WorkerSupervisor supervisor) => supervisor
          .loadPackage(
            WorkerPackage(
              packageId: artifact.packageId,
              artifact: artifact.lease,
              settings: settings,
            ),
          )
          .andThen((PackageLoadResponse response) async {
            final sessions = <WorkerSourceSession>[
              for (final LoadedSource s in response.sources)
                WorkerSourceSession(
                  supervisor: supervisor,
                  identity: SourceIdentity(
                    ecosystem: iosTachiEcosystem,
                    packageId: artifact.packageId,
                    sourceId: s.sourceId,
                    artifact: artifact.binding,
                  ),
                  displayName: s.language == null
                      ? s.name
                      : '${s.name} (${s.language})',
                  capabilities: s.capabilities,
                  settingsRevision: settings.revision,
                ),
            ];
            final package = _HarnessPackage(
              this,
              supervisor,
              artifact,
              sessions,
            );
            _packages[artifact.packageId] = package;
            return SourceSuccess<SourcePackage>(package);
          }),
    );
  }

  Future<void> close() async {
    for (final _HarnessPackage p in _packages.values.toList()) {
      await p.close();
    }
    _packages.clear();
    await _scope.close();
  }
}

final class _HarnessPackage implements SourcePackage {
  _HarnessPackage(
    this._harness,
    this._supervisor,
    this._artifact,
    this.sessions,
  );

  final _IosTachiHarness _harness;
  final WorkerSupervisor _supervisor;
  final _PreparedArtifact _artifact;
  bool _closed = false;

  @override
  String get packageId => _artifact.packageId;

  @override
  final List<WorkerSourceSession> sessions;

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    for (final WorkerSourceSession s in sessions) {
      await s.close();
    }
    if (identical(_harness._packages[packageId], this)) {
      _harness._packages.remove(packageId);
    }
    if (_supervisor.state == WorkerState.ready ||
        _supervisor.state == WorkerState.restarting) {
      await _supervisor.unloadPackage(packageId);
    }
    _artifact.lease.release();
  }
}
