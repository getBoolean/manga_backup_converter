import 'dart:typed_data';

import 'package:checks/checks.dart';
import 'package:manga_backup_core/manga_backup_core.dart';
import 'package:source_runtime/source_contracts.dart';
import 'package:test/scaffolding.dart';

import 'writer_fixtures.dart';

/// The build clock every writer here gets; no chapter read time may equal it.
final DateTime _clock = DateTime.utc(2026, 12, 1, 12);
final DateTime _completedRead = DateTime.utc(2024);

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
      final (MangaConversionPlan p, Map<ReadTimeFallback, int> counts) = resolveChapterReadTimes(
        plan(_manga(lastRead: DateTime.utc(2024, 6), dateAdded: DateTime.utc(2023))),
      );
      check(times(p)).deepEquals(<String, DateTime?>{
        'ch-1': _completedRead,
        'ch-2': DateTime.utc(2024, 6),
        // A bookmark alone is not a read: no time.
        'ch-3': null,
      });
      check(counts).deepEquals(<ReadTimeFallback, int>{ReadTimeFallback.mangaLastRead: 1});
    });

    test('then the latest chapter read date, then the date added', () {
      final (MangaConversionPlan latest, Map<ReadTimeFallback, int> c1) = resolveChapterReadTimes(
        plan(_manga(dateAdded: DateTime.utc(2023))),
      );
      check(times(latest)['ch-2']).equals(_completedRead);
      check(c1).deepEquals(<ReadTimeFallback, int>{ReadTimeFallback.latestChapterRead: 1});

      final (MangaConversionPlan added, Map<ReadTimeFallback, int> c2) = resolveChapterReadTimes(
        plan(_manga(dateAdded: DateTime.utc(2023), step1Dated: false)),
      );
      check(times(added)).deepEquals(<String, DateTime?>{
        'ch-1': DateTime.utc(2023),
        'ch-2': DateTime.utc(2023),
        'ch-3': null,
      });
      check(c2).deepEquals(<ReadTimeFallback, int>{ReadTimeFallback.dateAdded: 2});
    });

    test('with no date at all the chapters keep no time', () {
      final (MangaConversionPlan p, Map<ReadTimeFallback, int> counts) = resolveChapterReadTimes(
        plan(_manga(step1Dated: false)),
      );
      check(times(p).values).every((Subject<DateTime?> it) => it.isNull());
      check(counts).deepEquals(<ReadTimeFallback, int>{ReadTimeFallback.unknown: 2});
    });
  });

  for (final _Writer w in _writers) {
    group('${w.builder.format.alias} writer', () {
      test('a partly read chapter without its own time is not older than the completed one, '
          'never the build clock or a sentinel', () async {
        final (Map<String, DateTime?> times, ConversionReport report) = await _write(w, _manga());
        // Step 1 and Step 2 were opened; the bookmark-only Step 3 was not.
        check(times.keys.toSet()).deepEquals(<String>{'ch-1', 'ch-2'});
        check(times['ch-1']).isNotNull().equals(_completedRead);
        final DateTime partial = times['ch-2']!;
        check(partial.isBefore(times['ch-1']!)).isFalse();
        check(partial).not((Subject<DateTime> it) => it.equals(_clock));
        check(partial.millisecondsSinceEpoch).not((Subject<int> it) => it.equals(0));
        check(report.notes).any((Subject<String> it) => it.contains('latest chapter read date is written'));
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
