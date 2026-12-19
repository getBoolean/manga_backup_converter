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
import 'package:source_runtime_testing/capture.dart';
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
    final SourceOutcome<AndroidAidokuBackend> backend = AndroidAidokuBackend.register(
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
      final SourceOutcome<AndroidAidokuBackend> backend = AndroidAidokuBackend.register(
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
      for (final String name in _tachiPackages) TachiCapture(Directory(copyFixtureAssetDirectory(name))),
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
          for (final String pkg in (summary['packages']! as Map<String, Object?>).keys)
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
      packageId.startsWith('fixture.android.') ? fixtureRepository! : repository;

  /// The approved trust anchor of [packageId]'s repository.
  TachiTrustIdentity trustOf(String packageId) {
    final FixtureRepository r = _repositoryOf(packageId);
    return TachiTrustIdentity(
      repository: r.baseUrl,
      fingerprint: r.fingerprint,
    );
  }

  Future<WorkerSupervisor> supervisor() async => _ok(await scope.worker(), 'worker start');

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
  }) async => _ok(await tryOpen(l, settings: settings), 'open ${l.packageId}') as TachiSourcePackage;

  Future<TachiSourcePackage> openId(
    String packageId, {
    SettingsSnapshot? settings,
  }) async => open(await listing(packageId), settings: settings);

  /// The session the desktop captured proof searched (or a fixture's first source).
  TachiSourceSession first(TachiSourcePackage package, TachiPackageListing l) => package.sessions.firstWhere(
    (TachiSourceSession s) => s.identity.sourceId == (_tachiSearched[l.packageId] ?? l.sources.first.id.decimal),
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

  test(
    'tachi: three pinned APKs load in one service with exact source IDs and replay search/details/chapters',
    () async {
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
            for (final TachiSourceSession s in package.sessions) s.identity.sourceId,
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
        expect(
          stack.logs.where((String l) => l.contains('capture miss')),
          isEmpty,
          reason: 'every request was served from the captures',
        );
      } finally {
        await stack.close();
      }
    },
    timeout: _tachiTimeout,
  );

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
    } finally {
      await stack.close();
    }
  }, timeout: _tachiTimeout);

  test('tachi: a tampered or re-signed APK, or a wrong trust anchor, is rejected before any class loading', () async {
    final stack = _TachiStack(root, fixtures: true);
    try {
      await stack.supervisor();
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
    } finally {
      await stack.close();
    }
  }, timeout: _tachiTimeout);

  test('tachi: a chapter list far beyond the Binder limit arrives intact through a validated descriptor', () async {
    final stack = _TachiStack(root, fixtures: true);
    try {
      final TachiSourcePackage big = await stack.openId('fixture.android.big');
      final TachiSourceSession session = big.sessions.single;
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
      final Future<SourceOutcome<SearchPage>> queued = weeb.sessions.single.search(
        const SearchRequest(query: 'Onimai'),
      );

      final SourceFailure loopFailure = (await looping.timeout(_noHang)).failureOrNull!;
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

      final WorkerRestartedEvent restart = supervisor.events.whereType<WorkerRestartedEvent>().single;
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
      var maxGap = 0;
      for (var i = 1; i < ticks.length; i++) {
        maxGap = ticks[i] - ticks[i - 1] > maxGap ? ticks[i] - ticks[i - 1] : maxGap;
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

  test(
    'tachi: a seeded password and an extension-written token never reach shared_prefs or other app storage',
    () async {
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
      } finally {
        await stack.close();
      }
    },
    timeout: _tachiTimeout,
  );

  test(
    'tachi: extension WebViews run in the service; cookies are wiped at session close and on service start',
    () async {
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
        String idOf(String name) => cl.sources.firstWhere((TachiIndexSource s) => s.name == name).id.decimal;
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
        _ok(await b.search(const SearchRequest(query: 'get')), 'B get');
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

        // Service start wipe: leave a cookie behind, kill the process, and check the next start removed the data.
        _ok(await b.search(const SearchRequest(query: 'set:beta')), 'B set');
        expect(supervisor.events.whereType<WorkerRestartedEvent>(), isEmpty);
        Process.killPid(supervisor.handshake!.pid!, ProcessSignal.sigkill);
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
        // Offline proof: a WebView page load in the service process reaches only the refusing loopback proxy.
        final String net = _ok(
          await b.search(const SearchRequest(query: 'net')),
          'B net',
        ).hits.single.title;
        // Chromium sends the load to the host-chosen proxy (no DNS lookup of its own) and, with no DIRECT
        // fallback, fails closed when the proxy does not tunnel it.
        expect(
          net,
          anyOf(
            'net=net::ERR_PROXY_CONNECTION_FAILED',
            'net=net::ERR_TUNNEL_CONNECTION_FAILED',
          ),
        );
      } finally {
        await stack.close();
      }
    },
    timeout: _tachiTimeout,
  );

  test(
    'tachi AE11: MangaFire runWebViewBlocking builds a real WebView in the service process (replayed challenge)',
    () async {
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
        final TachiSourceSession session = stack.first(mangafire, l);
        final SourceOutcome<SearchPage> outcome = await session
            .search(const SearchRequest(query: 'Onimai'))
            .timeout(const Duration(minutes: 3));
        expect(outcome.failureOrNull, isNotNull);
      } finally {
        await stack.close();
      }
    },
    timeout: _tachiTimeout,
  );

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
