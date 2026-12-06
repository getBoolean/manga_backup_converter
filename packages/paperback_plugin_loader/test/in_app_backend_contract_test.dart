@TestOn('vm')
@Timeout(Duration(minutes: 10))
library;

import 'dart:async';

import 'package:checks/checks.dart';
import 'package:paperback_plugin_loader/paperback_plugin_loader.dart';
import 'package:source_runtime/source_runtime.dart';
import 'package:test/scaffolding.dart';

import 'runtime/test_support.dart';
import 'support/in_app_support.dart';
import 'support/paperback_scenarios.dart';
import 'support/scripted_browser_port.dart';

void main() {
  test('WeebCentral: 0.9 and 0.8 bundles run search, details and chapters in a worker isolate', () async {
    final InAppSiteRun run = await runSiteInIsolate(
      'weebcentral',
      limits: testLimits(operationDeadline: const Duration(minutes: 5)),
    );
    check(run.misses).isEmpty();
    check(run.runs.map((BundleRun r) => r.family).toList()).deepEquals(<PaperbackApiFamily>[
      PaperbackApiFamily.v09,
      PaperbackApiFamily.v08,
    ]);
    for (final BundleRun r in run.runs) {
      final SearchPage page = (r.page1! as SourceSuccess<SearchPage>).value;
      check(page.hits.first.ref.mangaId).isNotEmpty();
      final MangaSnapshot s = (r.details! as SourceSuccess<MangaSnapshot>).value;
      check(s.metadata.title).isNotEmpty();
      check(s.chapters).isNotEmpty();
      check(s.chapters.first.chapterId).isNotEmpty();
    }
  });

  test('MangaDex: 0.9 and 0.8 (community 3.0.6) complete the chapter feed in a worker isolate', () async {
    final InAppSiteRun run = await runSiteInIsolate(
      'mangadex',
      limits: testLimits(operationDeadline: const Duration(minutes: 5)),
    );
    check(run.misses).isEmpty();
    final BundleRun inkdex = run.runs.firstWhere((BundleRun r) => r.family == PaperbackApiFamily.v09);
    final MangaSnapshot s = (inkdex.details! as SourceSuccess<MangaSnapshot>).value;
    check(s.metadata.title).isNotEmpty();
    check(s.chapters).isNotEmpty();
    final BundleRun community = run.runs.firstWhere((BundleRun r) => r.family == PaperbackApiFamily.v08);
    final MangaSnapshot c = (community.details! as SourceSuccess<MangaSnapshot>).value;
    check(c.ref.mangaId).equals(community.detailsRef!.mangaId);
    check(c.chapters).isNotEmpty();
  });

  test('MangaFire 0.9: executeInWebView reaches the BrowserPort from the worker isolate', () async {
    final port = ScriptedBrowserPort(respond: (ScriptedPage page) => '{"matched":"","all":[]}');
    final InAppSiteRun run = await runSiteInIsolate(
      'mangafire',
      limits: testLimits(operationDeadline: const Duration(minutes: 5)),
      port: port,
    );
    check(run.misses).isEmpty();
    check(run.runs.single.page1)
        .isA<SourceFailed<SearchPage>>()
        .has((SourceFailed<SearchPage> f) => f.failure, 'failure')
        .isA<SourceErrorFailure>()
        .has((SourceErrorFailure f) => f.message, 'message')
        .contains('VRF capture timed out');
    check(port.pages).isNotEmpty();
    check(port.closed).length.equals(port.pages.length);
  });

  for (final mode in <String>['sync', 'jobs']) {
    test('a $mode JS loop ends at the native deadline and the isolate stays usable', () async {
      final PaperbackIsolateHost h = await startLoopIsolate(
        limits: testLimits(operationDeadline: const Duration(milliseconds: 400)),
      );
      try {
        final watch = Stopwatch()..start();
        final SourceOutcome<PaperbackSearchPage> reply = await h
            .search('Loop', mode, null)
            .timeout(const Duration(seconds: 10));
        watch.stop();
        check(reply.failureOrNull).isA<TimeoutFailure>();
        check(watch.elapsed).isLessThan(const Duration(seconds: 5));
        final SourceOutcome<PaperbackSearchPage> next = await h
            .search('Loop', 'again', null)
            .timeout(const Duration(seconds: 10));
        check(next.valueOrNull!.items.single['mangaId']).equals('ok:again');
      } finally {
        await h.close();
      }
    });
  }

  test('close interrupts a JS loop from the host isolate through the adopted interrupt token', () async {
    final PaperbackIsolateHost h = await startLoopIsolate(
      limits: testLimits(operationDeadline: const Duration(minutes: 5)),
    );
    final Future<SourceOutcome<PaperbackSearchPage>> pending = h.search('Loop', 'sync', null);
    await Future<void>.delayed(const Duration(milliseconds: 250));
    final watch = Stopwatch()..start();
    await h.close();
    final SourceOutcome<PaperbackSearchPage> outcome = await pending.timeout(const Duration(seconds: 5));
    watch.stop();
    check(outcome.failureOrNull).isA<CancelledFailure>();
    check(watch.elapsed).isLessThan(const Duration(seconds: 2));
  });

  test('memory exhaustion in one JS call stops at the native memory limit', () async {
    final PaperbackIsolateHost h = await startLoopIsolate(
      limits: testLimits(operationDeadline: const Duration(minutes: 5)),
    );
    try {
      final SourceOutcome<PaperbackSearchPage> reply = await h
          .search('Loop', 'memory', null)
          .timeout(const Duration(seconds: 30));
      check(reply.failureOrNull).isA<SourceErrorFailure>();
      check(reply.failureOrNull!.message).contains('memory limit');
    } finally {
      await h.close();
    }
  });

  test('a host call that never completes is bounded by the deadline', () async {
    final PaperbackIsolateHost h = await startLoopIsolate(
      limits: testLimits(operationDeadline: const Duration(milliseconds: 300)),
    );
    try {
      final SourceOutcome<PaperbackSearchPage> reply = await h
          .search('Loop', 'host', null)
          .timeout(const Duration(seconds: 10));
      check(reply.failureOrNull).isA<TimeoutFailure>();
    } finally {
      await h.close();
    }
  });
}
