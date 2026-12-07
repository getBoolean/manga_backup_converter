// U13: the Aidoku runner on Android (KTD22), U11's Tachi cases, U12's
// Paperback and app-process BrowserPort cases (android_u12_cases.dart) and
// U14's complete conversion jobs (android_u14_cases.dart) and the background
// gate inside jobs (android_background_cases.dart). Runs
// on an Android device or emulator:
//   flutter test integration_test/source_runners_android_test.dart -d <device>
//
// The existing Aidoku host runs unchanged in the app process (one WASM
// worker isolate per source: wasm3, the Rust scraper HTML backend, the POSIX
// WasmSemaphore, the postcard ABI), registered through the Android backend
// and driven only through the shared SourceProvider/SourceSession contract.
//
// No request reaches a server. The pinned .aix artifacts and the committed
// site captures are staged as Android debug assets and replayed; every case
// asserts that no request missed the captures. Each case prints one
// `U13_RECEIPT {json}` line, collected under
// docs/validation/source-runners/android/.

// ignore_for_file: avoid_print

import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:aidoku_plugin_loader/source_adapter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:integration_test/integration_test.dart';
import 'package:source_runtime/source_runtime.dart';
import 'package:source_runtime_android/source_runtime_android.dart';
import 'package:tachi_plugin_loader/tachi_plugin_loader.dart';
import 'package:tachi_plugin_loader/testing.dart';

import 'android_background_cases.dart';
import 'android_u12_cases.dart';
import 'android_u14_cases.dart';
import 'support/aidoku_device_cases.dart';
import 'support/android_conversion_harness.dart' show webViewOfflineUnavailable;

const Duration _noHang = aidokuNoHang;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late Directory root;
  late ArtifactCache cache;

  ReplayHttpClient replayFor(String sourceId) => ReplayHttpClient(
    loadCaptureSet(Directory('${root.path}/captures/$sourceId')),
  );

  Future<ArtifactLease> admit(AidokuQualification q) async {
    final Uint8List bytes = File('${root.path}/aix/${q.aix}').readAsBytesSync();
    return cache.admit(
      bytes,
      binding: ArtifactBinding(
        sha256: sha256Hex(bytes),
        kind: 'aix',
        version: q.version,
      ),
      profile: aidokuQualificationProfile,
      verifier: (_, _) {},
    );
  }

  /// Registers Aidoku through the Android backend (real dlopen of both
  /// native libraries) and returns the admitted provider.
  SourceProvider register(
    http.Client client, {
    AidokuDefaultsMapper? defaultsFor,
  }) {
    final SourceOutcome<AndroidAidokuBackend> backend =
        AndroidAidokuBackend.register(
          AidokuSourceProvider(httpClient: client, defaultsFor: defaultsFor),
        );
    expect(
      backend.failureOrNull,
      isNull,
      reason: 'Aidoku backend registration',
    );
    return backend.valueOrNull!.provider;
  }

  setUpAll(() {
    copyFixtureAssetDirectory('source_captures/_shared_bodies');
    root = Directory(copyFixtureAssetDirectory('source_captures/aidoku'));
    cache = ArtifactCache(
      Directory.systemTemp.createTempSync('u13_aidoku_cache'),
    );
  });

  tearDownAll(() => cache.root.deleteSync(recursive: true));

  testWidgets(
    '1. backend registration loads wasm3 and scraper in the app process',
    (_) async {
      final loaded = <String>[];
      final SourceOutcome<AndroidAidokuBackend> backend =
          AndroidAidokuBackend.register(
            AidokuSourceProvider(httpClient: aidokuNoNetworkClient),
            loadLibrary: (String name) {
              DynamicLibrary.open(name);
              loaded.add(name);
            },
          );
      expect(backend.failureOrNull, isNull);
      expect(loaded, aidokuNativeLibraries);
    },
  );

  registerAidokuQualificationCases(
    replayFor: replayFor,
    admit: admit,
    register: register,
    htmlBackendLabel: 'scraper',
  );

  _tachiCases();
}

// ---------------------------------------------------------------------------
// U11: original Tachi APK sources in the `:source_runtime` service (KTD17,
// KTD18, KTD19). The shared protocol worker runs in the service; the app
// drives it with the desktop WorkerSupervisor through AndroidTachiBackend, and
// tachi_plugin_loader's catalog, trust gate and artifact cache compose over it
// unchanged (artifact policy forced to APK). The pinned keiyoushi APKs and
// their site captures reach the device only through the plugin's debug asset
// folder; the worker replays the captures over a fail-closed loopback
// transport, and service-process WebViews go through a refusing loopback
// proxy, so no request reaches a server. Each case prints `U11_RECEIPT {json}`.
// ---------------------------------------------------------------------------

const List<String> _tachiPackages = <String>[
  'all.mangadex',
  'en.weebcentral',
  'all.mangafire',
];

/// The source the desktop captured proof searched in each package (CapturedProofTest).
const Map<String, String> _tachiSearched = <String, String>{
  'eu.kanade.tachiyomi.extension.all.mangadex': '2499283573021220255',
  'eu.kanade.tachiyomi.extension.en.weebcentral': '2131019126180322627',
  'eu.kanade.tachiyomi.extension.all.mangafire': '6084907896154116083',
};

T _ok<T>(SourceOutcome<T> outcome, String what) {
  if (outcome case SourceFailed<T>(:final SourceFailure failure)) {
    fail('$what failed: ${failure.code}: ${failure.message}');
  }
  return outcome.valueOrNull as T;
}

/// The `:source_runtime` diagnostics (gate channel, separate binding).
Future<Map<String, Object?>> _diagnostics([
  Map<String, Object?> args = const <String, Object?>{},
]) async {
  final gate = AndroidSourceRuntime();
  try {
    await gate.bind().timeout(_noHang);
    return jsonDecode(
      await gate.call('diagnostics', jsonEncode(args)).timeout(_noHang),
    ) as Map<String, Object?>;
  } finally {
    gate.dispose();
  }
}

/// One conversion's Tachi stack on Android: backend → scope → TachiRuntime.
///
/// Serves the keiyoushi captures and, with `fixtures`, the synthetic U11
/// fixture repository (`fixtures/source_captures/tachi-android/`, test-only
/// signer) from the debug asset folder.
final class _TachiStack {
  _TachiStack(
    this.root, {
    List<String> extraArguments = const <String>[],
    bool fixtures = false,
  }) {
    copyFixtureAssetDirectory('_shared_bodies');
    captures = <TachiCapture>[
      for (final String name in _tachiPackages)
        TachiCapture(Directory(copyFixtureAssetDirectory(name))),
    ];
    repository = FixtureRepository(
      baseUrl: keiyoushiRepository,
      captures: captures,
    );
    final repositories = <FixtureRepository>[repository];
    if (fixtures) {
      final String dir = copyFixtureAssetDirectory('android-fixtures');
      final summary = jsonDecode(
        File('$dir/fixtures.json').readAsStringSync(),
      ) as Map<String, Object?>;
      fixtureDirectory = dir;
      fixtureRepository = FixtureRepository(
        baseUrl: Uri.parse(summary['repository']! as String),
        name: 'U11 fixtures',
        fingerprint: summary['signingKeyFingerprint']! as String,
        captures: <TachiCapture>[
          for (final String pkg
              in (summary['packages']! as Map<String, Object?>).keys)
            TachiCapture(Directory('$dir/$pkg')),
        ],
      );
      repositories.add(fixtureRepository!);
    }
    backend = AndroidTachiBackend(
      arguments: <String>[
        for (final String name in _tachiPackages) ...<String>['--replay', name],
        // The worker refuses it where WebViews cannot be blocked (U14); the
        // WebView cases skip there.
        if (_webViewOffline == null) '--offline-browser',
        ...extraArguments,
      ],
    );
    scope = backend.scope(onLog: logs.add);
    fetch = FixtureFetch(repositories);
    catalog = TachiCatalog(fetch.call);
    runtime = TachiRuntime(
      worker: scope.worker,
      store: TachiArtifactStore(
        cache: ArtifactCache(Directory('${root.path}/cache')),
        fetch: fetch.call,
      ),
      policy: const TachiArtifactPolicy(all: TachiArtifactKind.apk),
    );
  }

  final Directory root;
  late final List<TachiCapture> captures;
  late final AndroidTachiBackend backend;
  late final ConversionRuntimeScope scope;
  late final FixtureRepository repository;
  FixtureRepository? fixtureRepository;
  String? fixtureDirectory;
  late final FixtureFetch fetch;
  late final TachiCatalog catalog;
  late final TachiRuntime runtime;
  final List<String> logs = <String>[];

  FixtureRepository _repositoryOf(String packageId) =>
      packageId.startsWith('fixture.android.')
      ? fixtureRepository!
      : repository;

  /// The approved trust anchor of [packageId]'s repository.
  TachiTrustIdentity trustOf(String packageId) {
    final FixtureRepository r = _repositoryOf(packageId);
    return TachiTrustIdentity(
      repository: r.baseUrl,
      fingerprint: r.fingerprint,
    );
  }

  Future<WorkerSupervisor> supervisor() async =>
      _ok(await scope.worker(), 'worker start');

  Future<TachiPackageListing> listing(String packageId) async {
    final FixtureRepository r = _repositoryOf(packageId);
    return (await catalog.fetchPackages(
      await catalog.fetchRepository(r.baseUrl),
    )).firstWhere(
      (TachiPackageListing l) => l.packageId == packageId,
    );
  }

  Future<SourceOutcome<TachiPreparedArtifact>> prepare(
    TachiPackageListing l, {
    TachiTrustIdentity? withTrust,
  }) => runtime.prepare(
    l,
    _ok(runtime.policy.select(l), 'artifact choice'),
    trust: withTrust ?? trustOf(l.packageId),
  );

  Future<SourceOutcome<SourcePackage>> tryOpen(
    TachiPackageListing l, {
    SettingsSnapshot? settings,
  }) async {
    final SourceOutcome<TachiPreparedArtifact> prepared = await prepare(l);
    if (prepared case SourceFailed<TachiPreparedArtifact>(
      :final SourceFailure failure,
    )) {
      return SourceFailed<SourcePackage>(failure);
    }
    return runtime.openPackage(
      prepared.valueOrNull!,
      settings ?? SettingsSnapshot(),
    );
  }

  Future<TachiSourcePackage> open(
    TachiPackageListing l, {
    SettingsSnapshot? settings,
  }) async =>
      _ok(await tryOpen(l, settings: settings), 'open ${l.packageId}')
          as TachiSourcePackage;

  Future<TachiSourcePackage> openId(
    String packageId, {
    SettingsSnapshot? settings,
  }) async => open(await listing(packageId), settings: settings);

  /// The session the desktop captured proof searched (or a fixture's first source).
  TachiSourceSession first(TachiSourcePackage package, TachiPackageListing l) =>
      package.sessions.firstWhere(
        (TachiSourceSession s) =>
            s.identity.sourceId ==
            (_tachiSearched[l.packageId] ?? l.sources.first.id.decimal),
      );

  Future<void> close() => scope.close();
}

/// Worker start, reloads and replayed rate limits take longer than the default 30 s.
const Timeout _tachiTimeout = Timeout(Duration(minutes: 4));

/// See [webViewOfflineUnavailable]; set by the Tachi group.
String? _webViewOffline;

/// Skips a case that loads pages in a WebView where they cannot be kept off
/// the network.
bool _skipWithoutOfflineWebView() {
  final String? reason = _webViewOffline;
  if (reason == null) return false;
  markTestSkipped('WebView network cannot be blocked here: $reason');
  return true;
}

void _tachiCases() {
  late Directory root;

  setUpAll(() async => _webViewOffline = await webViewOfflineUnavailable());

  setUp(() {
    root = Directory.systemTemp.createTempSync('u11_tachi');
  });

  tearDown(() async {
    if (root.existsSync()) root.deleteSync(recursive: true);
  });

  test('tachi: three pinned APKs load in one service with exact source IDs and replay search/details/chapters', () async {
    final stack = _TachiStack(root);
    try {
      final WorkerSupervisor supervisor = await stack.supervisor();
      final HandshakeResponse handshake = supervisor.handshake!;
      expect(handshake.worker, 'tachi-android');
      expect(
        handshake.pid,
        isNot(pid),
        reason: 'the worker runs in the :source_runtime process, not the app',
      );
      for (final TachiCapture capture in stack.captures) {
        final TachiPackageListing l = await stack.listing(capture.packageId);
        final TachiSourcePackage package = await stack.open(l);
        final loaded = <String>{
          for (final TachiSourceSession s in package.sessions)
            s.identity.sourceId,
        };
        final indexed = <String>{
          for (final TachiIndexSource s in l.sources) s.id.decimal,
        };
        expect(
          loaded,
          indexed,
          reason: '${l.packageId}: enumerated source IDs equal the index',
        );
        expect(package.sessions, hasLength(l.sources.length));
        final TachiSourceSession session = stack.first(package, l);
        final SearchPage page = _ok(
          await session.search(const SearchRequest(query: 'Onimai')),
          'search',
        );
        expect(page.hits, isNotEmpty);
        final MangaSnapshot snapshot = _ok(
          await session.fetchManga(page.hits.first.ref.withHandle(null)),
          'details',
        );
        expect(snapshot.ref.mangaId, page.hits.first.ref.mangaId);
        expect(snapshot.chapters, isNotEmpty);
      }
      final Map<String, Object?> d = await _diagnostics();
      final debug = d['debug']! as Map<String, Object?>;
      expect(
        debug['replayMisses'],
        isEmpty,
        reason: 'every request was served from the captures',
      );
      expect(
        d['liveLoaders'],
        3,
        reason: 'one class loader per package in the single service',
      );
      expect(
        d['pid'],
        handshake.pid,
        reason: 'all three packages live in the one service process',
      );
    } finally {
      await stack.close();
    }
  }, timeout: _tachiTimeout);

  test('tachi: two repositories share one service with distinct loaders; duplicate source IDs are rejected', () async {
    final stack = _TachiStack(root, fixtures: true);
    try {
      final TachiSourcePackage weeb = await stack.openId(
        'eu.kanade.tachiyomi.extension.en.weebcentral',
      );
      // Both fixture packages carry their own fixture.android.FixtureSource: same class name, two loaders.
      final TachiSourcePackage busy = await stack.openId(
        'fixture.android.busy',
      );
      final TachiSourcePackage dup = await stack.openId('fixture.android.dup');
      expect(weeb.sessions, isNotEmpty);
      final SourceOutcome<SourcePackage> clash = await stack.tryOpen(
        await stack.listing('fixture.android.dup2'),
      );
      final SourceFailure failure = clash.failureOrNull!;
      expect(failure, isA<ArtifactIncompatibleFailure>());
      expect(failure.message, contains('fixture.android.dup2'));
      expect(failure.message, contains('fixture.android.dup '));
      expect(failure.message, contains(dup.artifact.lease.binding.sha256));
      final SearchPage hits = _ok(
        await busy.sessions.single.search(const SearchRequest(query: 'plain')),
        'busy search',
      );
      expect(hits.hits.single.title, 'ok:plain');
      final Map<String, Object?> d = await _diagnostics();
      expect(
        d['liveLoaders'],
        3,
        reason: 'weebcentral, busy and dup; the rejected dup2 left no loader',
      );
      final List<Map<String, Object?>> staged = (d['staged']! as List<Object?>)
          .cast<Map<String, Object?>>();
      expect(staged, hasLength(3));
      for (final f in staged) {
        expect(
          f['mode'],
          'r--------',
          reason: '${f['name']} is staged read-only',
        );
        expect(f['canWrite'], isFalse);
      }
    } finally {
      await stack.close();
    }
  }, timeout: _tachiTimeout);

  test('tachi: a tampered or re-signed APK, or a wrong trust anchor, is rejected before any class loading', () async {
    final stack = _TachiStack(root, fixtures: true);
    try {
      await stack.supervisor();
      final Map<String, Object?> before = await _diagnostics();
      final TachiPackageListing weeb = await stack.listing(
        'eu.kanade.tachiyomi.extension.en.weebcentral',
      );
      final Uint8List original = stack.captures[1].bytesOf(
        TachiArtifactKind.apk,
      );
      final tampered = Uint8List.fromList(original);
      tampered[tampered.length ~/ 2] ^= 0x01;
      stack.fetch.overrides[weeb.apkUrl!] = tampered;
      final SourceFailure tamperedFailure = (await stack.prepare(
        weeb,
      )).failureOrNull!;
      expect(tamperedFailure, isA<ArtifactIncompatibleFailure>());
      stack.fetch.overrides.remove(weeb.apkUrl);
      // A fixture re-signed with an untrusted key, offered under the fixture repository's anchor.
      final TachiPackageListing busy = await stack.listing(
        'fixture.android.busy',
      );
      stack.fetch.overrides[busy.apkUrl!] = File(
        '${stack.fixtureDirectory}/resigned/fixture.android.busy-resigned.apk',
      ).readAsBytesSync();
      final SourceFailure resignedFailure = (await stack.prepare(
        busy,
      )).failureOrNull!;
      expect(resignedFailure, isA<ArtifactIncompatibleFailure>());
      expect(resignedFailure.message, contains('untrusted certificate'));
      stack.fetch.overrides.remove(busy.apkUrl);
      final SourceFailure wrongAnchor = (await stack.prepare(
        weeb,
        withTrust: TachiTrustIdentity(
          repository: keiyoushiRepository,
          fingerprint: stack.fixtureRepository!.fingerprint,
        ),
      )).failureOrNull!;
      expect(wrongAnchor, isA<ArtifactIncompatibleFailure>());
      final Map<String, Object?> after = await _diagnostics();
      expect(
        after['liveLoaders'],
        before['liveLoaders'],
        reason: 'no class loader was created',
      );
      expect(
        after['staged'],
        isEmpty,
        reason: 'nothing was staged for loading',
      );
    } finally {
      await stack.close();
    }
  }, timeout: _tachiTimeout);

  test('tachi: a chapter list far beyond the Binder limit arrives intact through a validated descriptor', () async {
    final stack = _TachiStack(root, fixtures: true);
    try {
      final TachiSourcePackage big = await stack.openId('fixture.android.big');
      final TachiSourceSession session = big.sessions.single;
      final Map<String, Object?> before = await _diagnostics();
      final SearchPage page = _ok(
        await session.search(const SearchRequest(query: '20000')),
        'search',
      );
      final MangaSnapshot snapshot = _ok(
        await session.fetchManga(page.hits.single.ref.withHandle(null)),
        'details',
      );
      expect(snapshot.chapters, hasLength(20000));
      expect(snapshot.chapters.last.title, startsWith('Chapter 19999 '));
      final int approxBytes = utf8
          .encode(
            jsonEncode(<Object?>[
              for (final c in snapshot.chapters) c.toJson(),
            ]),
          )
          .length;
      expect(
        approxBytes,
        greaterThan(1024 * 1024),
        reason: 'larger than the 1 MiB Binder buffer',
      );
      final Map<String, Object?> after = await _diagnostics();
      final int sent =
          (after['descriptorFramesSent']! as int) -
          (before['descriptorFramesSent']! as int);
      expect(sent, greaterThanOrEqualTo(1));
      expect(
        after['descriptorsClosed'],
        (after['descriptorFramesSent']! as int) +
            (after['descriptorFramesReceived']! as int),
        reason: 'the service closed every descriptor it sent or received',
      );
    } finally {
      await stack.close();
    }
  }, timeout: _tachiTimeout);

  test('tachi AE10: a CPU-looping source is killed by PID and every package rehydrates without retrying it', () async {
    // Small explicit limits (KTD25 lets tests override); the worker reports them in its handshake.
    final stack = _TachiStack(
      root,
      fixtures: true,
      // poolSize=1: the other package's request queues behind the loop.
      extraArguments: <String>[
        '--limit',
        'operationDeadlineMs=4000',
        '--limit',
        'cancelGraceMs=500',
        '--limit',
        'poolSize=1',
      ],
    );
    try {
      final TachiSourcePackage busy = await stack.openId(
        'fixture.android.busy',
      );
      final TachiSourcePackage weeb = await stack.openId(
        'eu.kanade.tachiyomi.extension.en.weebcentral',
      );
      final WorkerSupervisor supervisor = await stack.supervisor();
      final int pidBefore = supervisor.handshake!.pid!;
      final TachiSourceSession loop = busy.sessions.single;

      // Dart stays responsive: a 16 ms timer keeps ticking while the worker loops and restarts.
      final ticks = <int>[];
      final clock = Stopwatch()..start();
      final ticker = Timer.periodic(
        const Duration(milliseconds: 16),
        (_) => ticks.add(clock.elapsedMilliseconds),
      );

      final Future<SourceOutcome<SearchPage>> looping = loop.search(
        const SearchRequest(query: 'busy'),
      );
      // Queued behind the loop (pool size 1); its deadline runs from its own dispatch, not from queueing.
      await Future<void>.delayed(const Duration(milliseconds: 300));
      final Future<SourceOutcome<SearchPage>> queued = weeb.sessions.single
          .search(const SearchRequest(query: 'Onimai'));

      final SourceFailure loopFailure = (await looping.timeout(_noHang))
          .failureOrNull!;
      final SearchPage after = _ok(
        await queued.timeout(_noHang),
        'queued search across the restart',
      );
      ticker.cancel();
      expect(
        loopFailure,
        isA<TimeoutFailure>(),
        reason: 'the deadline op fails; it is not retried',
      );
      expect(after.hits, isNotEmpty);

      final WorkerRestartedEvent restart = supervisor.events
          .whereType<WorkerRestartedEvent>()
          .single;
      expect(
        restart.requeued,
        isNot(contains('search')),
        reason: 'the looping search was not re-sent',
      );
      expect(
        restart.reloadFailures,
        isEmpty,
        reason: 'every hosted package rehydrated',
      );
      final int pidAfter = supervisor.handshake!.pid!;
      expect(pidAfter, isNot(pidBefore));
      // The looping package was reloaded into the new process too, and answers.
      final SearchPage busyHits = _ok(
        await loop.search(const SearchRequest(query: 'plain')),
        'busy after restart',
      );
      expect(busyHits.hits.single.title, 'ok:plain');
      final Map<String, Object?> d = await _diagnostics();
      expect(d['pid'], pidAfter);
      expect(d['liveLoaders'], 2);
      var maxGap = 0;
      for (var i = 1; i < ticks.length; i++) {
        maxGap = ticks[i] - ticks[i - 1] > maxGap
            ? ticks[i] - ticks[i - 1]
            : maxGap;
      }
      expect(
        maxGap,
        lessThan(500),
        reason: 'the Flutter isolate stayed responsive',
      );
    } finally {
      await stack.close();
    }
  }, timeout: _tachiTimeout);

  test('tachi: a seeded password and an extension-written token never reach shared_prefs or other app storage', () async {
    final stack = _TachiStack(root, fixtures: true);
    final password = 'u11-secret-${DateTime.now().microsecondsSinceEpoch}';
    try {
      final TachiSourcePackage prefs = await stack.openId(
        'fixture.android.prefs',
        settings: SettingsSnapshot(
          secrets: <String, String>{'password': password},
        ),
      );
      final TachiSourceSession session = prefs.sessions.single;
      final SearchPage page = _ok(
        await session.search(const SearchRequest(query: 'q')),
        'search',
      );
      expect(page.hits.single.title, 'password=set;token=true');
      await session.close();
      final Map<String, Object?> d = await _diagnostics(<String, Object?>{
        'needles': <String>[password, '$password-token'],
      });
      final hits = d['needleHits']! as Map<String, Object?>;
      expect(
        hits['needle0'],
        isEmpty,
        reason: 'the password is in no file under the app data directory',
      );
      expect(
        hits['needle1'],
        isEmpty,
        reason: 'the token is in no file under the app data directory',
      );
    } finally {
      await stack.close();
    }
  }, timeout: _tachiTimeout);

  test('tachi: extension WebViews run in the service; cookies and web storage are wiped at session close and on service start', () async {
    if (_skipWithoutOfflineWebView()) return;
    final stack = _TachiStack(root, fixtures: true);
    try {
      final TachiSourcePackage cookies = await stack.openId(
        'fixture.android.cookies',
      );
      final WorkerSupervisor supervisor = await stack.supervisor();
      final TachiPackageListing cl = await stack.listing(
        'fixture.android.cookies',
      );
      String idOf(String name) => cl.sources
          .firstWhere((TachiIndexSource s) => s.name == name)
          .id
          .decimal;
      final TachiSourceSession a = cookies.sessions.firstWhere(
        (s) => s.identity.sourceId == idOf('Android Cookies A'),
      );
      final TachiSourceSession b = cookies.sessions.firstWhere(
        (s) => s.identity.sourceId == idOf('Android Cookies B'),
      );
      final String setTitle = _ok(
        await a.search(const SearchRequest(query: 'set:alpha')),
        'A set',
      ).hits.single.title;
      expect(
        setTitle,
        startsWith('webview=fixture:42;pid=${supervisor.handshake!.pid};'),
        reason: 'a real WebView in :source_runtime',
      );
      expect(setTitle, endsWith('cookies=k'));
      // Web storage (U12, carried from U11): stored in the same shared profile.
      Future<Map<String, Object?>> storage([String? set]) async =>
          (await _diagnostics(<String, Object?>{
                'webStorage': <String, Object?>{
                  'origin': 'https://cookies.test/',
                  'set': ?set,
                },
              }))['webStorage']!
              as Map<String, Object?>;
      final Map<String, Object?> stored = await storage('kept');
      expect(stored['value'], '"kept"');
      // One shared profile: until A's session closes, B sees A's cookie (isolation is reported unavailable).
      _ok(await b.search(const SearchRequest(query: 'get')), 'B get');
      final Map<String, Object?> d1 = await _diagnostics(<String, Object?>{
        'cookieUrls': <String>['https://cookies.test/'],
      });
      final isolation = d1['browserIsolation']! as Map<String, Object?>;
      expect(isolation['sourceBrowserIsolation'], 'unavailable');
      await a.close();
      final String afterClose = _ok(
        await b.search(const SearchRequest(query: 'get')),
        'B get after close',
      ).hits.single.title;
      expect(
        afterClose,
        endsWith('cookies='),
        reason: "A's session close wiped the shared WebView profile",
      );
      final Map<String, Object?> storageAfterClose = await storage();
      expect(
        storageAfterClose['value'],
        'null',
        reason: "A's session close wiped web storage",
      );
      final Map<String, Object?> d2 = await _diagnostics(<String, Object?>{
        'cookieUrls': <String>['https://cookies.test/'],
      });
      expect(
        (d2['cookieNames']! as Map<String, Object?>)['https://cookies.test/'],
        isEmpty,
      );

      // Service start wipe: leave a cookie behind, kill the process, and check the next start removed the data.
      _ok(await b.search(const SearchRequest(query: 'set:beta')), 'B set');
      expect((await storage('left-behind'))['value'], '"left-behind"');
      expect(supervisor.events.whereType<WorkerRestartedEvent>(), isEmpty);
      final gate = AndroidSourceRuntime();
      await gate.bind().timeout(_noHang);
      gate.kill();
      gate.dispose();
      final String afterRestart = _ok(
        await b.search(const SearchRequest(query: 'get')),
        'B get after restart',
      ).hits.single.title;
      expect(supervisor.events.whereType<WorkerRestartedEvent>(), hasLength(1));
      expect(
        afterRestart,
        endsWith('cookies='),
        reason: 'the restarted service wiped the WebView data first',
      );
      final Map<String, Object?> d3 = await _diagnostics();
      expect(d3['startupWipe'], contains('app_webview_source_runtime'));
      final Map<String, Object?> storageAfterRestart = await storage();
      expect(
        storageAfterRestart['value'],
        'null',
        reason: 'the restarted service wiped web storage first',
      );
      // Offline proof: a WebView page load in the service process reaches only the refusing loopback proxy.
      final String net = _ok(
        await b.search(const SearchRequest(query: 'net')),
        'B net',
      ).hits.single.title;
      final Map<String, Object?> d4 = await _diagnostics();
      // Chromium sends the load to the host-chosen proxy (no DNS lookup of its own) and, with no DIRECT
      // fallback, fails closed when the proxy does not tunnel it.
      expect(
        net,
        anyOf(
          'net=net::ERR_PROXY_CONNECTION_FAILED',
          'net=net::ERR_TUNNEL_CONNECTION_FAILED',
        ),
      );
      expect((d4['debug']! as Map<String, Object?>)['browserProxy'], 'applied');
    } finally {
      await stack.close();
    }
  }, timeout: _tachiTimeout);

  test('tachi AE11: MangaFire runWebViewBlocking builds a real WebView in the service process (replayed challenge)', () async {
    if (_skipWithoutOfflineWebView()) return;
    final stack = _TachiStack(
      root,
      extraArguments: <String>['--challenge-once', '/api/titles'],
    );
    try {
      final TachiPackageListing l = await stack.listing(
        'eu.kanade.tachiyomi.extension.all.mangafire',
      );
      final TachiSourcePackage mangafire = await stack.open(
        l,
        settings: SettingsSnapshot(
          values: const <String, Object>{'solve_captcha': true},
        ),
      );
      final WorkerSupervisor supervisor = await stack.supervisor();
      final TachiSourceSession session = stack.first(mangafire, l);
      await session
          .search(const SearchRequest(query: 'Onimai'))
          .timeout(const Duration(minutes: 3));
      final Map<String, Object?> d = await _diagnostics();
      final debug = d['debug']! as Map<String, Object?>;
      expect(debug['challengesServed'], 1, reason: 'the captcha 403 fired');
      final List<Map<String, Object?>> dirs =
          (d['webViewDataDirs']! as List<Object?>).cast<Map<String, Object?>>();
      expect(
        dirs.where(
          (Map<String, Object?> e) =>
              e['name'] == 'app_webview_source_runtime' &&
              (e['bytes']! as int) > 0,
        ),
        isNotEmpty,
        reason: "the extension's WebView ran in the :source_runtime process (its suffixed data directory)",
      );
      expect(d['pid'], supervisor.handshake!.pid);
    } finally {
      await stack.close();
    }
  }, timeout: _tachiTimeout);

  test('tachi: JNI global references return to baseline after repeated worker start and close', () async {
    Future<void> cycle() async {
      final stack = _TachiStack(root);
      await stack.supervisor();
      await stack.close();
    }

    await cycle(); // warm-up
    Map<String, Object?> sample() =>
        AndroidSourceRuntime.jniGlobalReferenceSummary();
    Future<void> settle() async {
      for (var i = 0; i < 3; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 200));
      }
    }

    await settle();
    final Map<String, Object?> before = sample();
    const rounds = 10;
    for (var i = 0; i < rounds; i++) {
      await cycle();
    }
    int owned(Map<String, Object?> s) {
      final Map<String, Object?> classes =
          (s['classes'] as Map<String, Object?>?) ?? const <String, Object?>{};
      var n = 0;
      for (final MapEntry<String, Object?> e in classes.entries) {
        if (e.key.contains('sourceruntime') ||
            e.key.contains('jni') ||
            e.key.contains('Proxy')) {
          n += e.value! as int;
        }
      }
      return n;
    }

    // References owned by package:jni listeners are released when the Java
    // proxy and the Dart side are both collected; give both GCs a bounded
    // chance (Dart: allocation pressure; Java: the summary runs its GC).
    Map<String, Object?> after = sample();
    for (var i = 0; i < 20 && owned(after) - owned(before) > 2; i++) {
      final garbage = <List<int>>[
        for (var j = 0; j < 64; j++) List<int>.filled(1 << 16, j),
      ];
      expect(garbage, hasLength(64));
      await settle();
      after = sample();
    }
    final total1 = after['total']! as int;
    expect(
      owned(after) - owned(before),
      lessThanOrEqualTo(2),
      reason: 'facade and listener references are released',
    );
    expect(total1, lessThan(50000));
  }, timeout: const Timeout(Duration(minutes: 10)));

  test('tachi: a visible challenge opens in the :source_runtime challenge Activity; non-web URLs are refused', () async {
    if (_skipWithoutOfflineWebView()) return;
    final stack = _TachiStack(root);
    try {
      final WorkerSupervisor supervisor = await stack.supervisor();
      final gate = AndroidSourceRuntime();
      await gate.bind().timeout(_noHang);
      try {
        final refused = jsonDecode(
          await gate.call(
            'showChallenge',
            jsonEncode(<String, Object?>{
              'url': 'file:///data/local/tmp/x.html',
            }),
          ),
        ) as Map<String, Object?>;
        expect(refused['result'], 'capability-unavailable');
        final shown = jsonDecode(
          await gate.call(
            'showChallenge',
            jsonEncode(<String, Object?>{
              'url': 'https://proxy-check.invalid/',
            }),
          ),
        ) as Map<String, Object?>;
        expect(shown['result'], 'shown');
        expect(
          shown['activityPid'],
          supervisor.handshake!.pid,
          reason: 'the challenge Activity runs in :source_runtime',
        );
        // Held on screen briefly so the run can be watched or captured.
        await Future<void>.delayed(const Duration(seconds: 2));
        final closed = jsonDecode(
          await gate.call('closeChallenge'),
        ) as Map<String, Object?>;
        expect(closed['result'], 'closed');
      } finally {
        gate.dispose();
      }
    } finally {
      await stack.close();
    }
  }, timeout: _tachiTimeout);

  test('tachi: the production configuration (no debug arguments) starts, handshakes and shuts down', () async {
    // Default backend: live transport, no replay, no proxy override. No package is
    // loaded, so nothing can reach a server.
    final backend = AndroidTachiBackend();
    final ConversionRuntimeScope scope = backend.scope();
    try {
      final WorkerSupervisor supervisor = _ok(
        await scope.worker(),
        'worker start',
      );
      final HandshakeResponse handshake = supervisor.handshake!;
      expect(handshake.worker, 'tachi-android');
      expect(handshake.pid, isNot(pid));
      expect(
        supervisor.limits!.operationDeadline,
        const Duration(milliseconds: 133260),
      );
      expect(
        supervisor.limits!.shutdownGrace,
        const Duration(milliseconds: 2075),
      );
    } finally {
      await scope.close();
    }
  }, timeout: _tachiTimeout);

  registerU12Cases();
  registerU14Cases();
  registerBackgroundCases();
}
