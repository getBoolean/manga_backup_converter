// U18: the Aidoku runner on iOS (KTD26). Runs on an iOS simulator or device:
//   flutter test integration_test/source_runners_ios_aidoku_test.dart -d <device> \
//     --dart-define=SRT_REPO_ROOT=$PWD
// Add --dart-define=SRT_MANUAL=true to run case 8, which waits for the app to
// be sent to the background and brought back (device automation or a person).
//
// The existing Aidoku host runs unchanged in the app process (one WASM
// worker isolate per source: wasm3, the SwiftSoup HTML backend, the GCD
// WasmSemaphore, the postcard ABI), registered through the iOS backend and
// driven only through the shared SourceProvider/SourceSession contract.
//
// No request reaches a server. The pinned .aix artifacts and the committed
// site captures are read from SRT_REPO_ROOT on the Simulator host filesystem
// so they never enter the app bundle. Every case asserts that no request
// missed the captures. Each case prints one `U18_RECEIPT {json}` line,
// collected under docs/validation/source-runners/ios/.

// ignore_for_file: do_not_use_environment

import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:aidoku_plugin_loader/source_adapter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:integration_test/integration_test.dart';
import 'package:source_runtime/source_runtime.dart';
import 'package:source_runtime_ios/source_runtime_ios.dart';
import 'package:source_runtime_testing/capture.dart';

import 'support/aidoku_device_cases.dart';

const String _repoRoot = String.fromEnvironment('SRT_REPO_ROOT');

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late Directory root;
  late ArtifactCache cache;

  ReplayHttpClient replayFor(String sourceId) => ReplayHttpClient(
    loadCaptureSet(
      Directory('$_repoRoot/fixtures/source_captures/aidoku/$sourceId'),
    ),
  );

  Future<ArtifactLease> admit(AidokuQualification q) async {
    final Uint8List bytes = File(
      '$_repoRoot/packages/sources/aidoku_plugin_loader/test/aidoku/fixtures/${q.aix}',
    ).readAsBytesSync();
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

  /// Registers Aidoku through the iOS backend (real dlopen of both bundled
  /// frameworks) and returns the backend.
  IosAidokuBackend registerBackend(
    http.Client client, {
    AidokuDefaultsMapper? defaultsFor,
  }) {
    final SourceOutcome<IosAidokuBackend> backend = IosAidokuBackend.register(
      AidokuSourceProvider(httpClient: client, defaultsFor: defaultsFor),
    );
    expect(
      backend.failureOrNull,
      isNull,
      reason: 'Aidoku backend registration',
    );
    return backend.valueOrNull!;
  }

  /// The admitted provider offered to the app.
  SourceProvider register(
    http.Client client, {
    AidokuDefaultsMapper? defaultsFor,
  }) => registerBackend(client, defaultsFor: defaultsFor).provider;

  setUpAll(() {
    if (_repoRoot.isEmpty) {
      throw StateError('Pass --dart-define=SRT_REPO_ROOT=<repository root>');
    }
    root = Directory.systemTemp.createTempSync('u18_aidoku');
    cache = ArtifactCache(Directory('${root.path}/cache'));
  });

  tearDownAll(() => root.deleteSync(recursive: true));

  testWidgets(
    '1. backend registration loads wasm3 and SwiftSoup from the app bundle',
    (_) async {
      final loaded = <String>[];
      final SourceOutcome<IosAidokuBackend> backend = IosAidokuBackend.register(
        AidokuSourceProvider(httpClient: aidokuNoNetworkClient),
        loadLibrary: (AidokuNativeLibrary l) {
          final path = '${appFrameworksDirectory()}/${l.framework}';
          final lib = DynamicLibrary.open(path);
          expect(lib.providesSymbol(l.symbol), isTrue, reason: l.symbol);
          loaded.add(l.framework);
        },
      );
      expect(backend.failureOrNull, isNull);
      expect(loaded, <String>[
        for (final AidokuNativeLibrary l in aidokuNativeLibraries) l.framework,
      ]);
    },
  );

  registerAidokuQualificationCases(
    replayFor: replayFor,
    admit: admit,
    register: register,
    htmlBackendLabel: 'SwiftSoup',
  );

  testWidgets(
    '7. backgrounding cancels in-flight calls once, refuses new ones, and resumes',
    (_) async {
      final ReplayHttpClient replay = replayFor('multi.mangadex');
      final IosAidokuBackend backend = registerBackend(
        AidokuSlowClient(replay, const Duration(seconds: 2)),
        defaultsFor: (_) => <String, dynamic>{
          'login': Uint8List.fromList(<int>[2, 0x7B, 0x7D]),
        },
      );
      final ArtifactLease lease = await admit(aidokuQualificationSources.first);
      final SourcePackage package = (await backend.provider.openPackage(
        lease,
        SettingsSnapshot(),
      )).valueOrNull!;
      try {
        final SourceSession session = package.sessions.single;
        final watch = Stopwatch()..start();
        final Future<SourceOutcome<SearchPage>> pending = session.search(
          const SearchRequest(query: 'Onimai'),
        );
        await Future<void>.delayed(const Duration(milliseconds: 300));
        expect(backend.pendingCalls, 1);
        backend.setBackgrounded(true);
        final SourceOutcome<SearchPage> cancelled = await pending.timeout(
          aidokuNoHang,
        );
        final int cancelMs = watch.elapsedMilliseconds;
        expect(cancelled.failureOrNull, isA<CancelledFailure>());
        expect(cancelled.failureOrNull!.message, appBackgroundedReason);
        expect(cancelMs, lessThan(2000));

        final SourceOutcome<SearchPage> refused = await session
            .search(const SearchRequest(query: 'Onimai'))
            .timeout(aidokuNoHang);
        expect(refused.failureOrNull, isA<CancelledFailure>());
        final SourceFailure? refusedOpen = (await backend.provider.openPackage(
          lease,
          SettingsSnapshot(),
        )).failureOrNull;
        expect(refusedOpen, isA<CancelledFailure>());

        backend.setBackgrounded(false);
        final SourceOutcome<SearchPage> next = await session
            .search(const SearchRequest(query: 'Onimai'))
            .timeout(aidokuNoHang);
        expect(next.valueOrNull?.hits, isNotEmpty);
        expect(replay.misses, isEmpty);
      } finally {
        await package.close();
        lease.release();
      }
    },
  );
}
