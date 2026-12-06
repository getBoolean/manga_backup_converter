import 'dart:typed_data';

import 'package:checks/checks.dart';
import 'package:manga_backup_core/manga_backup_core.dart';
import 'package:source_runtime/source_contracts.dart';
import 'package:test/scaffolding.dart';

import '../support/platforms.dart';
import 'writer_fixtures.dart';

/// The build clock every writer here gets; no chapter read time may equal it.
final DateTime _clock = DateTime.utc(2026, 12, 1, 12);
final DateTime _completedRead = DateTime.utc(2024);
const Duration _second = Duration(seconds: 1);

/// The six-directions input: Step 1 read on 2024-01-01, Step 2 left on its
/// fifth page with no read time, Step 3 bookmarked; manga dates optional.
SourceMangaData _manga({DateTime? lastRead, DateTime? dateAdded, bool step1Dated = true}) => SourceMangaData(
  details: MangaSearchDetails(title: 'Onimai'),
  sourceId: 'origin',
  sourceMangaKey: 'origin-key',
  lastRead: lastRead,
  dateAdded: dateAdded,
  chapters: <SourceChapter>[
    SourceChapter(
      title: 'One',
      chapterKey: 's1',
      chapterNumber: 1,
      isRead: true,
      dateRead: step1Dated ? _completedRead : null,
    ),
    SourceChapter(title: 'Two', chapterKey: 's2', chapterNumber: 2, lastPageIndex: 4, totalPages: 18),
    SourceChapter(title: 'Three', chapterKey: 's3', chapterNumber: 3, isBookmarked: true),
  ],
);

/// One writer under test: its runtime identity and a reader returning the
/// read time written for each destination chapter ID (`null` = a record with
/// no date; absent = no record).
typedef _Writer = ({
  TargetBackupBuilder builder,
  SourceIdentity identity,
  Map<String, DateTime?> Function(Uint8List bytes) readTimes,
});

final List<_Writer> _writers = <_Writer>[
  (
    builder: AidokuBackupBuilder(clock: () => _clock),
    identity: runtimeIdentity('aidoku', 'en.weebcentral'),
    readTimes: (Uint8List bytes) => <String, DateTime?>{
      for (final AidokuBackupHistory h in AidokuBackup.fromData(bytes).history ?? <AidokuBackupHistory>{})
        h.chapterId: h.dateRead.toUtc(),
    },
  ),
  (
    builder: PaperbackBackupBuilder(clock: () => _clock),
    identity: runtimeIdentity('paperback', 'WeebCentral'),
    readTimes: (Uint8List bytes) {
      final b = PaperbackBackup.fromData(bytes);
      final chapterIds = <String, String>{for (final PaperbackBackupChapter c in b.chapters!) c.id: c.chapterId};
      return <String, DateTime?>{
        for (final PaperbackBackupChapterProgressMarker m
            in b.chapterProgressMarker ?? <PaperbackBackupChapterProgressMarker>[])
          chapterIds[m.chapter.id]!: m.time.toUtc(),
      };
    },
  ),
  (
    builder: TachiBackupBuilder(clock: () => _clock),
    identity: runtimeIdentity('tachi', '2131019126180322627'),
    readTimes: (Uint8List bytes) => <String, DateTime?>{
      for (final TachiBackupHistory h in TachiBackup.fromData(bytes).backupManga.single.history)
        h.url: DateTime.fromMillisecondsSinceEpoch(h.lastRead, isUtc: true),
    },
  ),
];

Future<(Map<String, DateTime?>, ConversionReport)> _write(_Writer w, SourceMangaData manga) async {
  final MangaMatchConfirmation c = fetchedConfirmation(
    manga,
    w.identity,
    mangaId: 'm1',
    chapters: destinationChapters(prefix: 'ch-'),
  );
  final plans = <MangaConversionPlan>[planConversion(c)];
  final report = ConversionReport();
  final Uint8List bytes = await w.builder.build(plans, report: report).toData();
  check(w.builder.validate(bytes, plans)).isEmpty();
  return (w.readTimes(bytes), report);
}

void main() {
  group('resolveChapterReadTimes', () {
    MangaConversionPlan plan(SourceMangaData manga) => planConversion(
      fetchedConfirmation(
        manga,
        runtimeIdentity('aidoku', 'en.weebcentral'),
        mangaId: 'm1',
        chapters: destinationChapters(prefix: 'ch-'),
      ),
    );
    Map<String, DateTime?> times(MangaConversionPlan p) => <String, DateTime?>{
      for (final ChapterMatch m in p.reconciliation.matches) m.destination.chapterId: m.source.dateRead,
    };

    test("keeps a chapter's own time; the manga's last-read date comes first for the rest", () {
      final (MangaConversionPlan p, Map<ReadTimeFallback, int> counts, int reordered) = resolveChapterReadTimes(
        plan(_manga(lastRead: DateTime.utc(2024, 6), dateAdded: DateTime.utc(2023))),
      );
      check(times(p)).deepEquals(<String, DateTime?>{
        'ch-1': _completedRead,
        'ch-2': DateTime.utc(2024, 6),
        // A bookmark alone is not a read: no time.
        'ch-3': null,
      });
      check(counts).deepEquals(<ReadTimeFallback, int>{ReadTimeFallback.mangaLastRead: 1});
      check(reordered).equals(0);
    });

    test('then the latest chapter read date, then the date added', () {
      final (MangaConversionPlan latest, Map<ReadTimeFallback, int> c1, int r1) = resolveChapterReadTimes(
        plan(_manga(dateAdded: DateTime.utc(2023))),
      );
      // The latest chapter read date is Step 1's own: Step 2 follows it by 1 s.
      check(times(latest)['ch-2']).equals(_completedRead.add(_second));
      check(c1).deepEquals(<ReadTimeFallback, int>{ReadTimeFallback.latestChapterRead: 1});
      check(r1).equals(1);

      final (MangaConversionPlan added, Map<ReadTimeFallback, int> c2, int r2) = resolveChapterReadTimes(
        plan(_manga(dateAdded: DateTime.utc(2023), step1Dated: false)),
      );
      check(times(added)).deepEquals(<String, DateTime?>{
        'ch-1': DateTime.utc(2023),
        'ch-2': DateTime.utc(2023).add(_second),
        'ch-3': null,
      });
      check(c2).deepEquals(<ReadTimeFallback, int>{ReadTimeFallback.dateAdded: 2});
      check(r2).equals(1);
    });

    test('with no date at all the chapters keep no time', () {
      final (MangaConversionPlan p, Map<ReadTimeFallback, int> counts, int reordered) = resolveChapterReadTimes(
        plan(_manga(step1Dated: false)),
      );
      check(times(p).values).every((Subject<DateTime?> it) => it.isNull());
      check(counts).deepEquals(<ReadTimeFallback, int>{ReadTimeFallback.unknown: 2});
      check(reordered).equals(0);
    });

    group('fallback times follow reading order', () {
      /// A plan over explicit matches: each `(number, sourceOrder, dateRead)`
      /// is an opened source chapter matched to destination `ch-<key>`.
      MangaConversionPlan ordered(
        List<({String key, double? number, int order, DateTime? read})> chapters, {
        DateTime? lastRead,
      }) {
        final MangaConversionPlan base = plan(_manga(lastRead: lastRead));
        return MangaConversionPlan(
          confirmation: base.confirmation,
          statefulChapters: base.statefulChapters,
          reconciliation: ChapterReconciliation(
            matches: <ChapterMatch>[
              for (final c in chapters)
                ChapterMatch(
                  SourceChapter(
                    title: c.key,
                    chapterKey: 's-${c.key}',
                    chapterNumber: c.number,
                    isRead: true,
                    dateRead: c.read,
                  ),
                  PluginChapter(chapterId: 'ch-${c.key}', chapterNumber: c.number, sourceOrder: c.order),
                ),
            ],
            unresolved: const <UnresolvedChapter>[],
          ),
          orphanHistory: base.orphanHistory,
        );
      }

      test('several fallback chapters get strictly increasing times after the earlier real time', () {
        final last = DateTime.utc(2024, 3);
        final (MangaConversionPlan p, _, int reordered) = resolveChapterReadTimes(
          ordered(<({String key, double? number, int order, DateTime? read})>[
            // Listed newest first, as sources list them.
            (key: '4', number: 4, order: 0, read: null),
            (key: '3', number: 3, order: 1, read: null),
            (key: '2', number: 2, order: 2, read: null),
            (key: '1', number: 1, order: 3, read: last),
          ], lastRead: last),
        );
        check(times(p)).deepEquals(<String, DateTime?>{
          'ch-4': last.add(_second * 3),
          'ch-3': last.add(_second * 2),
          'ch-2': last.add(_second),
          'ch-1': last,
        });
        check(reordered).equals(3);
      });

      test('chapters with their own time are never changed', () {
        final last = DateTime.utc(2024, 3);
        final later = DateTime.utc(2024, 5);
        final older = DateTime.utc(2023, 5);
        final (MangaConversionPlan p, _, int reordered) = resolveChapterReadTimes(
          ordered(<({String key, double? number, int order, DateTime? read})>[
            (key: '1', number: 1, order: 3, read: later),
            (key: '2', number: 2, order: 2, read: null),
            // A later chapter read before the earlier ones keeps its time.
            (key: '3', number: 3, order: 1, read: older),
            (key: '4', number: 4, order: 0, read: null),
          ], lastRead: last),
        );
        check(times(p)).deepEquals(<String, DateTime?>{
          'ch-1': later,
          'ch-2': later.add(_second),
          'ch-3': older,
          'ch-4': later.add(_second * 2),
        });
        check(reordered).equals(2);
      });

      test('a fallback already newer than every earlier chapter is kept', () {
        final last = DateTime.utc(2024, 3);
        final (MangaConversionPlan p, _, int reordered) = resolveChapterReadTimes(
          ordered(<({String key, double? number, int order, DateTime? read})>[
            (key: '1', number: 1, order: 1, read: DateTime.utc(2024)),
            (key: '2', number: 2, order: 0, read: null),
          ], lastRead: last),
        );
        check(times(p)['ch-2']).equals(last);
        check(reordered).equals(0);
      });

      test('without chapter numbers the source list order (newest first) decides', () {
        final last = DateTime.utc(2024, 3);
        final (MangaConversionPlan p, _, int reordered) = resolveChapterReadTimes(
          ordered(<({String key, double? number, int order, DateTime? read})>[
            (key: 'b', number: null, order: 1, read: null),
            (key: 'c', number: null, order: 0, read: null),
            (key: 'a', number: 7, order: 2, read: last),
          ], lastRead: last),
        );
        check(times(p)).deepEquals(<String, DateTime?>{
          'ch-b': last.add(_second),
          'ch-c': last.add(_second * 2),
          'ch-a': last,
        });
        check(reordered).equals(2);
      });
    });
  });

  for (final _Writer w in _writers) {
    group('${w.builder.format.alias} writer', testOn: vmOnlyForMihon(w.builder.format), () {
      test('a partly read chapter without its own time is newer than the completed one, '
          'never the build clock or a sentinel', () async {
        final (Map<String, DateTime?> times, ConversionReport report) = await _write(w, _manga());
        // Step 1 and Step 2 were opened; the bookmark-only Step 3 was not.
        check(times.keys.toSet()).deepEquals(<String>{'ch-1', 'ch-2'});
        check(times['ch-1']).isNotNull().equals(_completedRead);
        final DateTime partial = times['ch-2']!;
        check(partial.isAfter(times['ch-1']!)).isTrue();
        check(partial).not((Subject<DateTime> it) => it.equals(_clock));
        check(partial.millisecondsSinceEpoch).not((Subject<int> it) => it.equals(0));
        check(report.notes).any((Subject<String> it) => it.contains('latest chapter read date is written'));
        check(report.notes).any((Subject<String> it) => it.startsWith('1 of those chapter(s) are written one second'));
      });

      test("the manga's last-read date wins over other chapters' dates", () async {
        final (Map<String, DateTime?> times, ConversionReport report) = await _write(
          w,
          _manga(lastRead: DateTime.utc(2024, 7), dateAdded: DateTime.utc(2023)),
        );
        check(times['ch-2']).equals(DateTime.utc(2024, 7));
        check(report.notes).any((Subject<String> it) => it.contains("the manga's last-read date is written"));
      });

      test('with no date at all, no clock value is written and the report says what was', () async {
        final (Map<String, DateTime?> times, ConversionReport report) = await _write(w, _manga(step1Dated: false));
        check(times.values.nonNulls).every((Subject<DateTime> it) => it.not((Subject<DateTime> d) => d.equals(_clock)));
        check(report.notes).any((Subject<String> it) => it.contains(w.builder.unknownReadTime));
        if (w.builder is TachiBackupBuilder) {
          // Mihon: no history row without a time; the chapter rows keep the state.
          check(times).isEmpty();
        }
      });
    });
  }

  test("an Aidoku history record at the epoch (the writer's unknown date) reads back as no date", () async {
    final Uint8List bytes = await AidokuBackupBuilder(clock: () => _clock).build(<MangaConversionPlan>[
      planConversion(
        fetchedConfirmation(
          _manga(step1Dated: false),
          runtimeIdentity('aidoku', 'en.weebcentral'),
          mangaId: 'm1',
          chapters: destinationChapters(prefix: 'ch-'),
        ),
      ),
    ]).toData();
    final AidokuBackup backup = AidokuBackup.fromData(bytes);
    check(backup.history!.map((AidokuBackupHistory h) => h.dateRead.toUtc()).toSet())
        .deepEquals(<DateTime>{aidokuUnknownDate});
    check(
      backup.sourceMangaDataEntries.single.history.map((SourceHistoryEntry h) => h.dateRead),
    ).every((Subject<DateTime?> it) => it.isNull());
  });
}
