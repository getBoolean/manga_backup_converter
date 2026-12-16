import 'package:collection/collection.dart';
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
/// Fallback times then follow reading order (see `_readingOrder`): walking the
/// matches from the first chapter to the last, a chapter that took a fallback
/// time gets one second past the latest time among the chapters before it
/// whenever its fallback would tie or precede that time. Chapters with their
/// own time are never changed. Paperback 0.8's Read Now opens the chapter whose
/// progress marker time is newest and breaks ties inconsistently, so a partly
/// read chapter must not tie the completed chapter before it.
///
/// Returns the plan writers write, how many chapters took each fallback, and
/// how many fallback times were moved later to follow reading order.
(MangaConversionPlan, Map<ReadTimeFallback, int>, int) resolveChapterReadTimes(MangaConversionPlan plan) {
  final List<ChapterMatch> matches = plan.reconciliation.matches;
  final int missing = matches.where(_needsTime).length;
  if (missing == 0) return (plan, const <ReadTimeFallback, int>{}, 0);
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
  if (time == null) return (plan, <ReadTimeFallback, int>{fallback: missing}, 0);

  final resolved = <ChapterMatch, DateTime>{};
  var adjusted = 0;
  DateTime? latestBefore;
  for (final ChapterMatch m in _readingOrder(matches)) {
    DateTime? t = m.source.dateRead;
    if (_needsTime(m)) {
      t = time;
      if (latestBefore != null && !t.isAfter(latestBefore)) {
        t = latestBefore.add(const Duration(seconds: 1));
        adjusted++;
      }
      resolved[m] = t;
    }
    if (t != null && (latestBefore == null || t.isAfter(latestBefore))) latestBefore = t;
  }
  return (
    MangaConversionPlan(
      confirmation: plan.confirmation,
      statefulChapters: plan.statefulChapters,
      reconciliation: ChapterReconciliation(
        matches: <ChapterMatch>[
          for (final ChapterMatch m in matches)
            if (resolved[m] case final DateTime t) ChapterMatch(m.source.withDateRead(t), m.destination) else m,
        ],
        unresolved: plan.reconciliation.unresolved,
        excluded: plan.reconciliation.excluded,
      ),
      orphanHistory: plan.orphanHistory,
      decisions: plan.decisions,
    ),
    <ReadTimeFallback, int>{fallback: missing},
    adjusted,
  );
}

/// [matches] from the first chapter a reader reads to the last: by chapter
/// number (the source chapter's, else the destination's) when every match has
/// one, otherwise by the destination source's list order, which every runtime
/// reports newest first (index 0 is the newest chapter), so it is walked from
/// the highest index down. The sort is stable.
List<ChapterMatch> _readingOrder(List<ChapterMatch> matches) {
  double? number(ChapterMatch m) => switch (m.source.chapterNumber) {
    final double n when n >= 0 => n,
    _ => switch (m.destination.chapterNumber) {
      final double n when n >= 0 => n,
      _ => null,
    },
  };
  final bool numbered = matches.every((ChapterMatch m) => number(m) != null);
  final List<ChapterMatch> ordered = matches.toList();
  int bySourceOrder(ChapterMatch a, ChapterMatch b) => b.destination.sourceOrder.compareTo(a.destination.sourceOrder);
  mergeSort(
    ordered,
    compare: numbered
        ? (ChapterMatch a, ChapterMatch b) => switch (number(a)!.compareTo(number(b)!)) {
            0 => bySourceOrder(a, b),
            final int c => c,
          }
        : bySourceOrder,
  );
  return ordered;
}
