// U15: complete local conversions on iOS through the app's composition root
// (R5, R9-R14, R17; AE7, AE8, AE11).
//
// Every job runs `ConversionService.convert` over `IosSourceRuntimes`: parse
// the input, run the destination runtime locally (Aidoku in wasm3, Paperback
// in a QuickJS worker isolate, Tachi in the embedded JVM), reconcile, build
// and validate the backup, and publish it inside the app sandbox. No desktop
// worker or helper endpoint exists in the app; every source request replays
// a committed capture (see support/ios_conversion_harness.dart).
//
//   tools/tachi-source-runner/ios/scripts/stage_runtime.sh iphonesimulator --test
//   flutter test integration_test/source_runners_ios_test.dart -d <udid> \
//     --dart-define=SRT_REPO_ROOT=$PWD
//
// Kill-and-relaunch runs in two launches of the same installation:
//   (built app, see the group; `flutter test` reinstalls between launches)
// Real backgrounding by hand (T3 device tools): --dart-define=SRT_MANUAL=true.
//
// Each case prints one `U15_RECEIPT {json}` line.

import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:manga_backup_core/manga_backup_core.dart';
import 'package:source_runtime/source_runtime.dart';

import 'support/ios_conversion_harness.dart';

void _expectBaseline(IosConversionHarness h) {
  final Map<String, Object?> r = h.resources();
  expect(r['browserSessions'], anyOf(isNull, 0), reason: '$r');
  expect(r['aidokuPendingCalls'], 0, reason: '$r');
  expect(r['liveVmWorkers'], 0, reason: '$r');
  expect(r['armedDeadlines'], 0, reason: '$r');
  expect(r['vmCount'], 1, reason: '$r');
}

void main() {
  final IntegrationTestWidgetsFlutterBinding binding =
      IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  final platformMessages = <String>{};

  group(
    'R5: six directions on the local iOS runtimes',
    () {
      late IosConversionHarness h;
      late int baselineRefs;

      setUpAll(() async {
        h = await IosConversionHarness.create();
        baselineRefs = h.runtimes.jvm!.globalRefCount;
        binding.defaultBinaryMessenger.allMessagesHandler =
            (String channel, MessageHandler? handler, ByteData? message) {
              platformMessages.add(channel);
              return binding.defaultBinaryMessenger.delegate.send(
                channel,
                message,
              );
            };
      });

      tearDownAll(() async {
        binding.defaultBinaryMessenger.allMessagesHandler = null;
        expect(
          h.logs.where((String l) => l.contains('capture miss')),
          isEmpty,
        );
        await h.close();
      });

      for (final (BackupFormat source, BackupFormat target) in r5Directions) {
        test('${source.alias} -> ${target.alias}', () async {
          final HarnessRun run = await h.convert(source, target);
          h.checkRun(run);
          _expectBaseline(h);
          expect(h.runtimes.jvm!.globalRefCount, baselineRefs);
          expect(run.maxTickGap, lessThan(const Duration(milliseconds: 500)));
        }, timeout: const Timeout(Duration(minutes: 10)));
      }

      test('no platform channel carried a source operation', () {
        // Flutter's own lifecycle/system channels may appear; no source or
        // runtime channel exists (KTD23).
        expect(
          platformMessages.where(
            (String c) => c.contains('source') || c.contains('runtime'),
          ),
          isEmpty,
        );
      });
    },
  );

  group('AE8: lifecycle inside conversion jobs', () {
    late IosConversionHarness h;

    setUpAll(
      () async => h = await IosConversionHarness.create(label: 'u15-ae8'),
    );
    tearDownAll(() => h.close());

    test('backgrounding mid-search cancels once, refuses work, then the job '
        'completes in the foreground and publishes one result', () async {
      final events = <String>[];
      final selection = ScriptedSelection(
        pick: 'weebcentral',
        acceptPartial: true,
        beforeSearch: (onSearch) async {
          h.aidokuSite.hold();
          final Future<PluginSearchResult?> first = searchOnce(
            onSearch,
            events,
          );
          await until(() => h.aidokuSite.inFlight > 0);
          h.runtimes.setBackgrounded(true);
          final PluginSearchResult? stale = await first;
          events.add('first:${stale?.title}');
          // While backgrounded new work is refused, not queued.
          final PluginSearchResult? refused = await searchOnce(
            onSearch,
            events,
          );
          events.add('refused:${refused?.title}');
          h.runtimes.setBackgrounded(false);
          h.aidokuSite.release();
          return searchOnce(onSearch, events);
        },
      );
      final HarnessRun run = await h.convert(
        const Mihon(),
        const Aidoku(),
        selection: selection,
      );
      h.checkRun(run);
      expect(events.first, startsWith('error:cancelled'));
      expect(events, contains('first:null'));
      expect(events, contains('refused:null'));
      expect(
        Directory(File(run.outputPath).parent.path).listSync(),
        hasLength(1),
      );
      _expectBaseline(h);
    }, timeout: const Timeout(Duration(minutes: 5)));

    test('cancelling an in-flight search leaves the session usable', () async {
      final selection = ScriptedSelection(
        pick: 'weebcentral',
        beforeSearch: (onSearch) async {
          h.aidokuSite.hold();
          final StreamSubscription<PluginSearchEvent> sub = onSearch('Onimai')
              .listen((_) {});
          await until(() => h.aidokuSite.inFlight > 0);
          await sub.cancel();
          h.aidokuSite.release();
          return searchOnce(onSearch, <String>[]);
        },
      );
      final HarnessRun run = await h.convert(
        const Paperback(),
        const Aidoku(),
        selection: selection,
      );
      h.checkRun(run);
      _expectBaseline(h);
    }, timeout: const Timeout(Duration(minutes: 5)));

    test('repeated jobs open and close every session and worker', () async {
      final int refs = h.runtimes.jvm!.globalRefCount;
      for (var i = 0; i < 2; i++) {
        for (final (BackupFormat s, BackupFormat t)
            in const <(BackupFormat, BackupFormat)>[
              (Aidoku(), Mihon()),
              (Mihon(), Paperback()),
              (Paperback(), Aidoku()),
            ]) {
          final HarnessRun run = await h.convert(s, t);
          h.checkRun(run);
          _expectBaseline(h);
        }
      }
      expect(h.runtimes.jvm!.globalRefCount, refs);
    }, timeout: const Timeout(Duration(minutes: 15)));
  });

  group('AE8: engine deadline inside a job', () {
    test('a Tachi call that never answers ends at the native deadline; '
        'nothing is published', () async {
      final IosConversionHarness h = await IosConversionHarness.create(
        label: 'u15-deadline',
        tachiNativeDeadline: const Duration(milliseconds: 1500),
        tachiReplayHang: const <String>['weebcentral.com'],
      );
      try {
        final selection = ScriptedSelection(pick: 'weebcentral');
        Object? error;
        try {
          await h.convert(const Aidoku(), const Mihon(), selection: selection);
        } on PartialConversionDeclined catch (e) {
          error = e;
        }
        expect(error, isA<PartialConversionDeclined>());
        expect(selection.searchFailures, isNotEmpty);
        final SourceFailure f = selection.searchFailures.first.failure;
        expect(f, isA<TimeoutFailure>(), reason: '$f');
        expect(Directory('${h.root.path}/out').listSync(), isEmpty);
        _expectBaseline(h);
      } finally {
        await h.close();
      }
    }, timeout: const Timeout(Duration(minutes: 5)));
  });

  group(
    'AE11: browser path inside a conversion job',
    () {
      test('Paperback MangaFire 0.9 runs executeInWebView on WKWebView '
          '(offline replay; outcome recorded)', () async {
        final IosConversionHarness h = await IosConversionHarness.create(
          label: 'u15-ae11',
        );
        var maxSessions = 0;
        final poll = Timer.periodic(const Duration(milliseconds: 20), (_) {
          final int n = h.runtimes.browserPort!.sessions.length;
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
          // The browser path ran inside the job. Offline, the page cannot load
          // MangaFire's scripts, so the source reports a named error; the live
          // challenge path stays open (M3).
          expect(maxSessions, greaterThan(0));
          expect(error, isA<PartialConversionDeclined>());
          expect(selection.searchFailures, isNotEmpty);
          expect(Directory('${h.root.path}/out').listSync(), isEmpty);
          // Late WebView callbacks: every session closed with the job.
          expect(h.runtimes.browserPort!.sessions, isEmpty);
          _expectBaseline(h);
          // The port is usable for the next job.
          final HarnessRun next = await h.convert(
            const Mihon(),
            const Paperback(),
          );
          h.checkRun(next);
        } finally {
          poll.cancel();
          await h.close();
        }
      }, timeout: const Timeout(Duration(minutes: 10)));
    },
  );
}
