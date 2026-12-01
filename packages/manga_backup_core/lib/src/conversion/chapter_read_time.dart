import 'package:manga_backup_core/src/conversion/conversion_plan.dart';
import 'package:manga_backup_core/src/conversion/source_manga_data.dart';
import 'package:manga_backup_core/src/reconciliation/chapter_reconciler.dart';

/// Where a written chapter's read time came from when the source has none
/// for that chapter.
enum ReadTimeFallback {
  /// The manga's last-read date in the source.
  mangaLastRead,

  /// The latest read date among the manga's matched chapters (the source has
  /// no last-read date for the manga).
  latestChapterRead,

  /// The date the manga was added to the library.
  dateAdded,

  /// Nothing is known: the chapter keeps no read time and each writer does
  /// what its `unknownReadTime` says.
  unknown,
}

/// The manga-level last-read date when the source has none: the latest read
/// date among [matches], else the date added. `null` when neither is known
/// (a writer that needs a manga date picks its own last resort).
DateTime? lastReadFallback(SourceMangaData manga, Iterable<ChapterMatch> matches) =>
    _latestChapterRead(matches) ?? manga.dateAdded;

DateTime? _latestChapterRead(Iterable<ChapterMatch> matches) => matches
    .map((ChapterMatch m) => m.source.dateRead)
    .nonNulls
    .fold<DateTime?>(null, (DateTime? a, DateTime b) => a == null || b.isAfter(a) ? b : a);

bool _needsTime(ChapterMatch m) => m.source.hasReadHistory && m.source.dateRead == null;

/// Gives every matched chapter that was opened ([SourceChapter.hasReadHistory])
/// but has no read time of its own the best known time, one rule for every
/// writer: the chapter's own time (history already folded in), else the
/// manga's last-read date, else the latest matched chapter's read date, else
/// the date added. Never a sentinel and never the conversion clock; when
/// nothing is known the chapter keeps no time ([ReadTimeFallback.unknown]).
///
/// Returns the plan writers write and how many chapters took each fallback.
(MangaConversionPlan, Map<ReadTimeFallback, int>) resolveChapterReadTimes(MangaConversionPlan plan) {
  final List<ChapterMatch> matches = plan.reconciliation.matches;
  final int missing = matches.where(_needsTime).length;
  if (missing == 0) return (plan, const <ReadTimeFallback, int>{});
  final SourceMangaData manga = plan.sourceManga;
  final (DateTime? time, ReadTimeFallback fallback) = switch ((
    manga.lastRead,
    _latestChapterRead(matches),
    manga.dateAdded,
  )) {
    (final DateTime d, _, _) => (d, ReadTimeFallback.mangaLastRead),
    (null, final DateTime d, _) => (d, ReadTimeFallback.latestChapterRead),
    (null, null, final DateTime d) => (d, ReadTimeFallback.dateAdded),
    (null, null, null) => (null, ReadTimeFallback.unknown),
  };
  if (time == null) return (plan, <ReadTimeFallback, int>{fallback: missing});
  return (
    MangaConversionPlan(
      confirmation: plan.confirmation,
      statefulChapters: plan.statefulChapters,
      reconciliation: ChapterReconciliation(
        matches: <ChapterMatch>[
          for (final ChapterMatch m in matches)
            if (_needsTime(m)) ChapterMatch(m.source.withDateRead(time), m.destination) else m,
        ],
        unresolved: plan.reconciliation.unresolved,
        excluded: plan.reconciliation.excluded,
      ),
      orphanHistory: plan.orphanHistory,
      decisions: plan.decisions,
    ),
    <ReadTimeFallback, int>{fallback: missing},
  );
}
