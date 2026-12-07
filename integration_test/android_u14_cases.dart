// U14: complete local conversions on Android through the app's composition
// root (R5, R9-R12, R15-R17; AE9-AE11), registered by
// source_runners_android_test.dart.
//
// Every job runs `ConversionService.convert` over `AndroidSourceRuntimes`:
// parse the input, run the destination runtime locally (Aidoku in wasm3 in
// the app process, Paperback in a QuickJS worker isolate, Tachi in the
// `:source_runtime` service), reconcile, build and validate the backup, and
// publish it in app-private storage. Every source request replays a
// committed capture (support/android_conversion_harness.dart).
//
//   flutter test integration_test/source_runners_android_test.dart \
//     -d <device> --name U14
//
// Built-app cases (a real process kill, Activity recreation) run from an
// installed debug APK in two launches of the same installation; see
// [registerU14PhaseCases]. Real backgrounding by hand (T3 device tools):
// --dart-define=SRT_MANUAL=true.
//
// Each case prints one `U14_RECEIPT {json}` line.

import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:manga_backup_core/manga_backup_core.dart';
import 'package:source_runtime/source_runtime.dart';
import 'package:source_runtime_android/source_runtime_android.dart';

import 'support/android_conversion_harness.dart';

void _expectBaseline(AndroidConversionHarness h) {
  final Map<String, Object?> r = h.resources();
  expect(r['browserSessions'], anyOf(isNull, 0), reason: '$r');
  expect(r['tachiScopeOpen'], isFalse, reason: '$r');
}

/// Service processes that earlier cases of the same file left bound (U11
/// and U12 diagnostics bindings); they are not the conversions'.
List<int> _foreignServicePids = const <int>[];

/// Waits until the service process of a closed worker has exited, and
/// returns the service processes still alive besides the foreign ones.
Future<List<int>> _serviceGone() async {
  List<int> ours() =>
      servicePids().where((int p) => !_foreignServicePids.contains(p)).toList();
  try {
    await until(() => ours().isEmpty, timeout: const Duration(seconds: 15));
  } on TimeoutException {
    // Reported by the caller.
  }
  return ours();
}

/// The Tachi WeebCentral hit among [hits] (a fixture package may also
/// answer "Onimai").
PluginSearchResult? _weebCentralHit(List<PluginSearchResult> hits) => hits
    .where(
      (PluginSearchResult r) => r.ref.source.sourceId == tachiWeebCentralId,
    )
    .firstOrNull;

Future<List<PluginSearchResult>> _collect(
  Stream<PluginSearchEvent> events,
  List<String> log,
) async {
  final hits = <PluginSearchResult>[];
  await for (final PluginSearchEvent e in events) {
    switch (e) {
      case PluginSearchResults():
        hits.addAll(e.results);
      case PluginSearchError(:final PluginSearchFailure failure):
        log.add('error:${failure.failure.code}:${failure.failure.message}');
      case PluginSearchStarted():
        break;
    }
  }
  return hits;
}

/// Registers the U14 cases of a `flutter test` run.
void registerU14Cases() {
  group('U14 R5: six directions on the local Android runtimes', () {
    late AndroidConversionHarness h;
    var started = false;

    setUpAll(() async {
      // Earlier cases in the same file (U11 diagnostics bindings) may leave
      // a service process that ends on its own; starting the runtimes must
      // not add one.
      _foreignServicePids = const <int>[];
      _foreignServicePids = await _serviceGone();
      h = await AndroidConversionHarness.create();
      started = true;
      expect(
        servicePids().where((int p) => !_foreignServicePids.contains(p)),
        isEmpty,
        reason: 'starting the runtimes binds no service',
      );
    });

    tearDownAll(() async {
      if (!started) return;
      expect(h.replayMisses, 0);
      await h.close();
    });

    for (final (BackupFormat source, BackupFormat target) in r5Directions) {
      test('U14 ${source.alias} -> ${target.alias}', () async {
        final HarnessRun run = await h.convert(source, target);
        h.checkRun(run);
        _expectBaseline(h);
        expect(
          await _serviceGone(),
          isEmpty,
          reason: 'the service ends with the conversion',
        );
        expect(run.maxTickGap, lessThan(const Duration(seconds: 1)));
        expect(
          h.outDir.listSync().whereType<File>().where(
            (File f) => f.path.endsWith('.tmp'),
          ),
          isEmpty,
        );
      }, timeout: const Timeout(Duration(minutes: 10)));
    }
  });

  group('U14 AE10: Tachi service death and a hung call inside a job', () {
    test(
      'U14 AE10: a killed service and a deadline-killed CPU loop are fenced; '
      'packages rehydrate; the job publishes one complete backup',
      () async {
        final AndroidConversionHarness h =
            await AndroidConversionHarness.create(
              label: 'u14-ae10',
              fixtureRepository: true,
              tachiArguments: const <String>[
                // Above the replayed qualification p99 (U11 benchmark:
                // 4442 ms), so WeebCentral details fit; the busy loop still
                // runs into it.
                '--limit',
                'operationDeadlineMs=15000',
                '--limit',
                'cancelGraceMs=500',
              ],
            );
        final events = <String>[];
        var restarts = <WorkerRestartedEvent>[];
        try {
          final selection = ScriptedSelection(
            pick: 'weebcentral',
            alsoPick: const <String>['fixture.android.busy'],
            beforeSearch: (onSearch) async {
              // A search fans out to every picked package; WeebCentral's
              // replay has no capture for "busy" and fails closed (a named
              // capture miss), which is expected here.
              //
              // 1. Service death while a call is in flight: the busy source
              //    loops on "busy"; the app kills the service process.
              final Future<List<PluginSearchResult>> killed = _collect(
                onSearch('busy'),
                events,
              );
              await until(() => h.tachiSupervisor?.pid != null);
              await Future<void>.delayed(const Duration(milliseconds: 800));
              final int victim = h.tachiSupervisor!.pid!;
              expect(servicePids(), contains(victim));
              events.add('kill');
              Process.killPid(victim, ProcessSignal.sigkill);
              await killed;
              events.add('after-kill');
              // 2. A hung call: the loop runs into the 15 s operation
              //    deadline, cooperative cancel cannot settle it, and the
              //    supervisor kills the PID and restarts.
              await _collect(onSearch('busy'), events);
              events.add('after-deadline');
              // 3. The job goes on in the rehydrated worker.
              final List<PluginSearchResult> hits = await _collect(
                onSearch('Onimai'),
                events,
              );
              events.add(
                'onimai-hits:${hits.map((PluginSearchResult r) => r.ref.source.sourceId).toList()}',
              );
              restarts = h.tachiSupervisor!.events
                  .whereType<WorkerRestartedEvent>()
                  .toList();
              return _weebCentralHit(hits);
            },
          );
          final HarnessRun run = await h.convert(
            const Aidoku(),
            const Mihon(),
            selection: selection,
          );
          h.checkRun(run);
          expect(
            h.tachiSupervisor,
            isNull,
            reason: 'the job closed its worker',
          );
          expect(h.outDir.listSync(), hasLength(1));
          // One restart for the death, at least one for the deadline.
          expect(restarts.length, greaterThanOrEqualTo(2), reason: '$restarts');
          expect(
            restarts.expand((WorkerRestartedEvent r) => r.reloadFailures),
            isEmpty,
            reason: 'every hosted package rehydrated',
          );
          expect(
            events.where((String e) => e.startsWith('error:timeout')),
            isNotEmpty,
            reason: '$events',
          );
          _expectBaseline(h);
        } finally {
          await h.close();
        }
      },
      timeout: const Timeout(Duration(minutes: 8)),
    );
  });

  group('U14 AE11: browser paths inside conversion jobs', () {
    test('U14 AE11: Paperback MangaFire 0.9 runs executeInWebView on the '
        'app-process WebView (offline replay; outcome recorded)', () async {
      final AndroidConversionHarness h = await AndroidConversionHarness.create(
        label: 'u14-ae11-pb',
      );
      if (h.webViewOfflineUnavailableReason case final String reason) {
        await h.close();
        markTestSkipped('WebView network cannot be blocked here: $reason');
        return;
      }
      var maxSessions = 0;
      final poll = Timer.periodic(const Duration(milliseconds: 20), (_) {
        final int n = h.runtimes.browserPort?.sessions.length ?? 0;
        if (n > maxSessions) maxSessions = n;
      });
      try {
        final selection = ScriptedSelection(pick: 'mangafire');
        Object? error;
        try {
          await h.convert(
            const Aidoku(),
            const Paperback(),
            selection: selection,
          );
        } on PartialConversionDeclined catch (e) {
          error = e;
        }
        poll.cancel();
        expect(h.runtimes.browserPort, isNotNull);
        expect(maxSessions, greaterThan(0));
        expect(error, isA<PartialConversionDeclined>());
        expect(selection.searchFailures, isNotEmpty);
        expect(h.outDir.listSync(), isEmpty);
        expect(h.runtimes.browserPort!.sessions, isEmpty);
        _expectBaseline(h);
        // The port serves the next job.
        h.checkRun(await h.convert(const Mihon(), const Paperback()));
      } finally {
        poll.cancel();
        await h.close();
      }
    }, timeout: const Timeout(Duration(minutes: 10)));

    test('U14 AE11: Tachi MangaFire runWebViewBlocking runs in the service '
        'inside a job (replayed challenge; outcome recorded)', () async {
      final AndroidConversionHarness h = await AndroidConversionHarness.create(
        label: 'u14-ae11-tachi',
        tachiArguments: const <String>['--challenge-once', '/api/titles'],
      );
      if (h.webViewOfflineUnavailableReason case final String reason) {
        await h.close();
        markTestSkipped('WebView network cannot be blocked here: $reason');
        return;
      }
      try {
        final selection = ScriptedSelection(pick: 'mangafire');
        Object? error;
        try {
          await h.convert(const Aidoku(), const Mihon(), selection: selection);
        } on PartialConversionDeclined catch (e) {
          error = e;
        }
        expect(error, isA<PartialConversionDeclined>());
        expect(selection.searchFailures, isNotEmpty);
        expect(h.outDir.listSync(), isEmpty);
        _expectBaseline(h);
      } finally {
        await h.close();
      }
    }, timeout: const Timeout(Duration(minutes: 10)));
  });

  group('U14 replay mode fails closed', () {
    test('U14 the Tachi worker refuses --offline-browser where WebView '
        'network cannot be blocked', () async {
      final String? unavailable = await webViewOfflineUnavailable();
      if (unavailable == null) {
        markTestSkipped('This WebView supports PROXY_OVERRIDE');
        return;
      }
      final ConversionRuntimeScope scope = AndroidTachiBackend(
        arguments: const <String>['--offline-browser'],
      ).scope();
      final watch = Stopwatch()..start();
      try {
        final SourceOutcome<WorkerSupervisor> started = await scope.worker();
        final SourceFailure? failure = started.failureOrNull;
        expect(failure, isNotNull, reason: 'the worker must not start');
        expect(failure!.message, contains('cannot block WebView network'));
        expect(watch.elapsed, lessThan(androidTachiHandshakeDeadline));
      } finally {
        await scope.close();
      }
    }, timeout: const Timeout(Duration(minutes: 2)));
  });
}
