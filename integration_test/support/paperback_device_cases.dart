// Shared Paperback in-app QuickJS worker isolate test cases for mobile device
// suites (U10 iOS, U12 Android).

import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter_test/flutter_test.dart';
import 'package:paperback_plugin_loader/paperback_plugin_loader.dart';
import 'package:quickjs/quickjs.dart';
import 'package:source_runtime/source_runtime.dart';

import '../../packages/paperback_plugin_loader/test/support/in_app_support.dart';
import '../../packages/paperback_plugin_loader/test/support/paperback_scenarios.dart';

/// Small override limits for loop/kill/deadline cases (contract-test values, KTD25).
PaperbackRuntimeLimits paperbackLoopLimits(
  Duration deadline, {
  int memory = 64 * 1024 * 1024,
}) => PaperbackRuntimeLimits(
  memoryLimitBytes: memory,
  maxStackBytes: 256 * 1024,
  operationDeadline: deadline,
  jobSlice: const Duration(milliseconds: 5),
);

/// Verifies QuickJS-ng evaluates on both the root isolate and a worker isolate,
/// returning diagnostic metrics for the platform receipt.
Future<Map<String, Object?>> verifyQuickJsRootAndWorker() async {
  final runtime = JsRuntime();
  final JsContext c = runtime.newContext();
  final Object? sum = c.toDart(c.eval('6 * 7'));
  runtime.dispose();
  expect(sum, 42);
  final Map<String, Object?> worker = await Isolate.run(() {
    final r = JsRuntime();
    final JsContext ctx = r.newContext();
    final Object? v = ctx.toDart(ctx.eval('[1,2,3].map(x => x * 2).join(",")'));
    r.dispose();
    return <String, Object?>{
      'value': v,
      'threadStack': QuickJs.threadStackAvailable(),
    };
  });
  expect(worker['value'], '2,4,6');
  return <String, Object?>{
    'rootThreadStack': QuickJs.threadStackAvailable(),
    'workerThreadStack': worker['threadStack'],
    'physicalMemory': QuickJs.physicalMemory(),
    'processors': Platform.numberOfProcessors,
  };
}

/// Registers the shared Paperback in-app worker isolate cases:
/// WeebCentral 0.9/0.8, MangaDex 0.9/0.8, sync/jobs JS loop native deadlines,
/// root-isolate kill, and host-call deadline + protocol 1.3 interaction pause.
void registerPaperbackIsolateCoreCases({
  required PaperbackRuntimeLimits Function() siteLimits,
  required Duration? Function() deadlineHeadroom,
  required SupervisorLimits supervisorLimits,
  required void Function(String scenario, Map<String, Object?> data) record,
  bool includeMangahub = false,
  bool includeMemoryExhaustion = false,
}) {
  test(
    'AE4: WeebCentral 0.9 and 0.8 bundles search, fetch details and chapters (KTD25 limits)',
    () async {
      final InAppSiteRun run = await runSiteInIsolate(
        'weebcentral',
        limits: siteLimits(),
        deadlineHeadroom: deadlineHeadroom() ?? Duration.zero,
        supervisorLimits: supervisorLimits,
      );
      record('paperback-weebcentral', <String, Object?>{
        'runs': <Object?>[for (final BundleRun r in run.runs) r.toJson()],
        'misses': run.misses,
      });
      expect(run.misses, isEmpty);
      expect(
        run.runs.map((BundleRun r) => r.family).toList(),
        <PaperbackApiFamily>[PaperbackApiFamily.v09, PaperbackApiFamily.v08],
      );
      for (final BundleRun r in run.runs) {
        final SearchPage page = (r.page1! as SourceSuccess<SearchPage>).value;
        expect(page.hits.first.ref.mangaId, isNotEmpty);
        expect(page.hits.first.title, isNotEmpty);
        final MangaSnapshot s =
            (r.details! as SourceSuccess<MangaSnapshot>).value;
        expect(s.ref.mangaId, page.hits.first.ref.mangaId);
        expect(s.chapters, isNotEmpty);
        expect(s.chapters.first.chapterId, isNotEmpty);
      }
    },
    timeout: const Timeout(Duration(minutes: 10)),
  );

  test(
    'AE4: MangaDex 0.9 and 0.8 (community 3.0.6) complete the JSON chapter feed',
    () async {
      final InAppSiteRun run = await runSiteInIsolate(
        'mangadex',
        limits: siteLimits(),
        deadlineHeadroom: deadlineHeadroom() ?? Duration.zero,
        supervisorLimits: supervisorLimits,
      );
      record('paperback-mangadex', <String, Object?>{
        'runs': <Object?>[for (final BundleRun r in run.runs) r.toJson()],
        'misses': run.misses,
      });
      expect(run.misses, isEmpty);
      final BundleRun inkdex = run.runs.firstWhere(
        (BundleRun r) => r.family == PaperbackApiFamily.v09,
      );
      final MangaSnapshot s =
          (inkdex.details! as SourceSuccess<MangaSnapshot>).value;
      expect(s.metadata.title, isNotEmpty);
      expect(s.chapters, isNotEmpty);
      final BundleRun community = run.runs.firstWhere(
        (BundleRun r) => r.family == PaperbackApiFamily.v08,
      );
      final MangaSnapshot c =
          (community.details! as SourceSuccess<MangaSnapshot>).value;
      expect(c.ref.mangaId, community.detailsRef!.mangaId);
      expect(c.chapters, isNotEmpty);
    },
    timeout: const Timeout(Duration(minutes: 10)),
  );

  if (includeMangahub) {
    test(
      'AE4: Mangahub 0.8 (Cloudflare-fronted) searches, fetches details and chapters from its capture',
      () async {
        final InAppSiteRun run = await runSiteInIsolate(
          'mangahub',
          limits: siteLimits(),
          deadlineHeadroom: deadlineHeadroom() ?? Duration.zero,
          supervisorLimits: supervisorLimits,
        );
        record('paperback-mangahub', <String, Object?>{
          'runs': <Object?>[for (final BundleRun r in run.runs) r.toJson()],
          'misses': run.misses,
        });
        expect(run.misses, isEmpty);
        final BundleRun r = run.runs.single;
        expect(r.family, PaperbackApiFamily.v08);
        final SearchPage page = (r.page1! as SourceSuccess<SearchPage>).value;
        expect(page.hits, isNotEmpty);
        final MangaSnapshot s =
            (r.details! as SourceSuccess<MangaSnapshot>).value;
        expect(page.hits.map((h) => h.ref.mangaId), contains(s.ref.mangaId));
        expect(s.metadata.title, isNotEmpty);
        expect(s.chapters, isNotEmpty);
      },
      timeout: const Timeout(Duration(minutes: 10)),
    );
  }

  for (final mode in <String>['sync', 'jobs']) {
    test(
      'a $mode JS loop ends at the native deadline while the worker isolate is blocked',
      () async {
        final IsolateWorkerHarness h = await IsolateWorkerHarness.start(
          PaperbackIsolateWorkerConfig(
            limits: paperbackLoopLimits(const Duration(milliseconds: 400)),
            clientFactory: () => LoggingReplayClient(const <String>[]),
            adapterFactory: (_, _, _) => const LoopingAdapter(),
          ),
        );
        await h.handshake();
        expect((await h.loadLoopPackage()).error, isNull);
        final watch = Stopwatch()..start();
        final String id = h.search(mode);
        await Future<void>.delayed(const Duration(milliseconds: 100));
        h.cancel(id);
        final ProtocolFrame reply = await h
            .reply(id)
            .timeout(const Duration(seconds: 10));
        watch.stop();
        final code = reply.error!['code']! as String;
        record('loop-$mode', <String, Object?>{
          'code': code,
          'elapsedMs': watch.elapsedMilliseconds,
        });
        if (mode == 'sync') expect(code, 'timeout');
        expect(<String>{'timeout', 'cancelled'}, contains(code));
        final ProtocolFrame next = await h
            .reply(h.search('again'))
            .timeout(const Duration(seconds: 10));
        expect(next.ok!['warnings'], <String>['ok:again']);
        expect(await h.shutdown(), 0);
      },
    );
  }

  if (includeMemoryExhaustion) {
    test(
      'memory exhaustion in one JS call stops at the native memory limit while the isolate is blocked',
      () async {
        final IsolateWorkerHarness h = await IsolateWorkerHarness.start(
          PaperbackIsolateWorkerConfig(
            limits: paperbackLoopLimits(
              const Duration(minutes: 5),
              memory: 16 * 1024 * 1024,
            ),
            clientFactory: () => LoggingReplayClient(const <String>[]),
            adapterFactory: (_, _, _) => const LoopingAdapter(),
          ),
        );
        await h.handshake();
        expect((await h.loadLoopPackage()).error, isNull);
        final watch = Stopwatch()..start();
        final ProtocolFrame reply = await h
            .reply(h.search('memory'))
            .timeout(const Duration(seconds: 30));
        watch.stop();
        record('memory-exhaustion', <String, Object?>{
          'code': reply.error!['code'],
          'message': reply.error!['message'],
          'elapsedMs': watch.elapsedMilliseconds,
        });
        expect(reply.error!['code'], 'source-error');
        expect(reply.error!['message']! as String, contains('memory limit'));
        expect(await h.shutdown(), 0);
      },
    );
  }

  test(
    'kill stops a JS loop from the root isolate through the adopted interrupt token',
    () async {
      final IsolateWorkerHarness h = await IsolateWorkerHarness.start(
        PaperbackIsolateWorkerConfig(
          limits: paperbackLoopLimits(const Duration(minutes: 5)),
          clientFactory: () => LoggingReplayClient(const <String>[]),
          adapterFactory: (_, _, _) => const LoopingAdapter(),
        ),
      );
      await h.handshake();
      expect((await h.loadLoopPackage()).error, isNull);
      h.search('sync');
      await Future<void>.delayed(const Duration(milliseconds: 300));
      final watch = Stopwatch()..start();
      expect(h.process.kill(), isTrue);
      final int exit = await h.process.exitCode.timeout(
        const Duration(seconds: 10),
      );
      watch.stop();
      record('kill', <String, Object?>{
        'exit': exit,
        'elapsedMs': watch.elapsedMilliseconds,
      });
      expect(exit, -9);
      expect(watch.elapsed, lessThan(const Duration(seconds: 2)));
    },
  );

  test(
    'a host call that never completes is bounded by the deadline; interaction events pause it',
    () async {
      const deadline = Duration(milliseconds: 300);
      final IsolateWorkerHarness h = await IsolateWorkerHarness.start(
        PaperbackIsolateWorkerConfig(
          limits: paperbackLoopLimits(deadline),
          clientFactory: () => LoggingReplayClient(const <String>[]),
          adapterFactory: (_, _, _) => const LoopingAdapter(),
        ),
      );
      await h.handshake();
      expect((await h.loadLoopPackage()).error, isNull);
      expect(
        (await h.reply(h.search('host')).timeout(const Duration(seconds: 10)))
            .error!['code'],
        'timeout',
      );
      final String id = h.search('host');
      ProtocolFrame? early;
      final Future<ProtocolFrame> reply = h.reply(id);
      unawaited(reply.then((ProtocolFrame f) => early = f));
      h.event(
        WorkerInteractionStarted.op,
        WorkerInteractionStarted(of: id, timeout: deadline * 10).toJson(),
      );
      await Future<void>.delayed(deadline * 4);
      expect(early, isNull);
      h.event(
        WorkerInteractionEnded.op,
        WorkerInteractionEnded(of: id, paused: deadline * 4).toJson(),
      );
      final watch = Stopwatch()..start();
      final ProtocolFrame done = await reply.timeout(
        const Duration(seconds: 10),
      );
      expect(done.error!['code'], 'timeout');
      expect(await h.shutdown(), 0);
      record('host-call-deadline-and-pause', <String, Object?>{
        'deadlineMs': deadline.inMilliseconds,
        'pausedMs': (deadline * 4).inMilliseconds,
        'resumedToTimeoutMs': watch.elapsedMilliseconds,
      });
    },
  );
}
