// The saved page position across Aidoku, Paperback and Mihon
// (docs/validation/source-runners/page-numbering.md): the core holds a
// 0-based page index; Mihon `lastPageRead` and Paperback `lastPage` are
// 0-based indexes, Aidoku `history.progress` is a 1-based page number
// (`-1` for a completed chapter, `<= 0` = no position).

import 'dart:typed_data';

import 'package:checks/checks.dart';
import 'package:manga_backup_core/manga_backup_core.dart';
import 'package:source_runtime/source_contracts.dart';
import 'package:test/scaffolding.dart';

import '../fixtures/paperback_fixtures.dart' as fx;
import 'writer_fixtures.dart';

/// The page the reader shows for the partly read chapter (1-based, as on
/// screen): the fifth page.
const int displayedPage = 5;

/// What each format stores for [displayedPage].
int storedFor(BackupFormat format) => switch (format) {
  Aidoku() => displayedPage, // 1-based page number
  _ => displayedPage - 1, // Mihon and Paperback: 0-based page index
};

const List<BackupFormat> formats = <BackupFormat>[Aidoku(), Paperback(), Mihon()];

SourceIdentity identityFor(BackupFormat format) => switch (format) {
  Aidoku() => runtimeIdentity('aidoku', 'en.weebcentral'),
  Paperback() => runtimeIdentity('paperback', 'WeebCentral'),
  _ => runtimeIdentity('tachi', '1234567890123456789'),
};

TargetBackupBuilder writerFor(BackupFormat format) => FormatRegistry.portable().writerFor(format)!;

/// Step 1 read, Step 2 open on [displayedPage], Step 3 untouched.
SourceMangaData library({required int? step2Index}) => SourceMangaData(
  details: MangaSearchDetails(title: 'Onimai'),
  categories: const <String>['Reading'],
  dateAdded: DateTime.utc(2024, 1, 2),
  chapters: <SourceChapter>[
    SourceChapter(title: 'Step 1', chapterKey: 's1', chapterNumber: 1, isRead: true, dateRead: DateTime.utc(2024, 3)),
    SourceChapter(
      title: 'Step 2',
      chapterKey: 's2',
      chapterNumber: 2,
      lastPageIndex: step2Index,
      totalPages: 18,
      dateRead: DateTime.utc(2024, 3, 4),
    ),
    SourceChapter(title: 'Step 3', chapterKey: 's3', chapterNumber: 3),
  ],
);

List<NativeChapter> steps(String prefix) => <NativeChapter>[
  for (var i = 3; i >= 1; i--)
    NativeChapter(chapterId: '$prefix$i', sourceOrder: 3 - i, chapterNumber: i.toDouble(), title: 'Step $i'),
];

/// Writes [manga] as [format] through the format's own writer.
Future<Uint8List> write(BackupFormat format, SourceMangaData manga) {
  final MangaMatchConfirmation c = fetchedConfirmation(
    manga,
    identityFor(format),
    mangaId: 'm-${format.alias}',
    chapters: steps('${format.alias}-'),
  );
  return writerFor(format).build(<MangaConversionPlan>[planConversion(c)]).toData();
}

/// What [bytes] (a [format] backup) stores for the chapter titled
/// [title]: the raw page field and the completed flag, read from the
/// format's own records — no core conversion involved.
({int? page, bool completed}) stored(BackupFormat format, Uint8List bytes, String title) {
  switch (format) {
    case Aidoku():
      final AidokuBackup b = AidokuBackup.fromData(bytes);
      final String id = b.chapters!.singleWhere((AidokuBackupChapter c) => c.title == title).id;
      final AidokuBackupHistory? h = b.history?.where((AidokuBackupHistory h) => h.chapterId == id).firstOrNull;
      return (page: h?.progress, completed: h?.completed ?? false);
    case Paperback():
      final b = PaperbackBackup.fromData(bytes);
      final String id = b.chapters!.singleWhere((PaperbackBackupChapter c) => c.name == title).id;
      final PaperbackBackupChapterProgressMarker? m = b.chapterProgressMarker!
          .where((PaperbackBackupChapterProgressMarker m) => m.chapter.id == id)
          .firstOrNull;
      return (page: m?.lastPage, completed: m?.completed ?? false);
    default:
      final TachiBackupChapter c = TachiBackup.fromData(
        bytes,
      ).backupManga.single.chapters.singleWhere((TachiBackupChapter c) => c.name == title);
      return (page: c.lastPageRead, completed: c.read);
  }
}

/// The core's view of [bytes]: the chapter titled [title] with its history
/// merged in.
SourceChapter decoded(BackupFormat format, Uint8List bytes, String title) {
  final ConvertableBackup backup = switch (format) {
    Aidoku() => AidokuBackup.fromData(bytes),
    Paperback() => PaperbackBackup.fromData(bytes),
    _ => TachiBackup.fromData(bytes),
  };
  return mergeHistoryIntoChapters(
    backup.sourceMangaDataEntries.single,
  ).$1.singleWhere((SourceChapter c) => c.title == title);
}

void main() {
  group('Aidoku progress ↔ core page index', () {
    test('decoding: a 1-based page number becomes a 0-based index; <= 0 is no position', () {
      check(aidokuProgressToPageIndex(5)).equals(4);
      check(aidokuProgressToPageIndex(1)).equals(0);
      check(aidokuProgressToPageIndex(0)).isNull();
      check(aidokuProgressToPageIndex(-1)).isNull(); // what Aidoku writes for a completed chapter
      check(aidokuProgressToPageIndex(null)).isNull();
    });

    test('encoding: a 0-based index becomes a 1-based page number', () {
      check(aidokuProgressFromPageIndex(4)).equals(5);
      check(aidokuProgressFromPageIndex(0)).equals(1);
      check(aidokuProgressFromPageIndex(null)).isNull();
    });

    // VM only: under dart2js the pinned propertylistserialization fork's binary
    // reader builds integers with 32-bit bitwise ops, so -1 reads as 4294967295.
    test('the Aidoku codec reads history progress as a page number', testOn: 'vm', () async {
      final backup = AidokuBackup(
        library: <AidokuBackupLibraryManga>{
          AidokuBackupLibraryManga(
            mangaId: 'm',
            sourceId: 's',
            categories: const <String>[],
            dateAdded: DateTime.utc(2024),
            lastOpened: DateTime.utc(2024),
            lastUpdated: DateTime.utc(2024),
            lastRead: null,
          ),
        },
        history: <AidokuBackupHistory>{
          for (final (String id, int? progress, bool completed) in <(String, int?, bool)>[
            ('c1', -1, true),
            ('c2', 6, false),
            ('c3', 0, false),
          ])
            AidokuBackupHistory(
              dateRead: DateTime.utc(2024),
              sourceId: 's',
              chapterId: id,
              mangaId: 'm',
              progress: progress,
              total: 14,
              completed: completed,
            ),
        },
        manga: <AidokuBackupManga>{AidokuBackupManga(id: 'm', sourceId: 's', title: 'T')},
        chapters: <AidokuBackupChapter>{
          for (var i = 1; i <= 3; i++)
            AidokuBackupChapter(
              id: 'c$i',
              mangaId: 'm',
              sourceId: 's',
              title: 'Step $i',
              chapter: i.toDouble(),
              volume: null,
              scanlator: null,
              lang: 'en',
              dateUploaded: null,
              sourceOrder: i,
            ),
        },
        trackItems: null,
        categories: null,
        sources: <String>{'s'},
        date: DateTime.utc(2024),
        name: null,
        version: '0.6.10',
      );
      final Uint8List bytes = await backup.toData();
      final SourceChapter one = decoded(const Aidoku(), bytes, 'Step 1');
      check(one.isRead).isTrue();
      check(one.lastPageIndex).isNull(); // completed: -1 is no page
      check(decoded(const Aidoku(), bytes, 'Step 2').lastPageIndex).equals(5); // page 6
      check(decoded(const Aidoku(), bytes, 'Step 3').lastPageIndex).isNull();
    });
  });

  test('the Paperback codec reads lastPage as a 0-based index, the first page included', () {
    final Uint8List bytes = fx.buildPaperbackArchive(<String, Map<String, dynamic>>{
      '__MANGA_INFO_V4': <String, dynamic>{
        'i': fx.mangaInfoJson('i', titles: <String>['T']),
      },
      '__SOURCE_MANGA_V4': <String, dynamic>{'sm': fx.sourceMangaJson('sm', mangaInfoId: 'i')},
      '__CHAPTER_V4': <String, dynamic>{
        'c1': fx.chapterJson('c1', sourceMangaId: 'sm', chapNum: 1, name: 'Step 1'),
        'c2': fx.chapterJson('c2', sourceMangaId: 'sm', chapNum: 2, name: 'Step 2'),
      },
      '__CHAPTER_PROGRESS_MARKER_V4-1': <String, dynamic>{
        'c1': fx.progressMarkerJson('c1', completed: false),
        'c2': fx.progressMarkerJson('c2', completed: false, lastPage: 4),
      },
      '__LIBRARY_MANGA_V4': <String, dynamic>{'l': fx.libraryMangaJson('l', primarySourceId: 'sm')},
    });
    check(decoded(const Paperback(), bytes, 'Step 1').lastPageIndex).equals(0); // opened on page 1
    check(decoded(const Paperback(), bytes, 'Step 2').lastPageIndex).equals(4); // page 5
  });

  test("Mihon's lastPageRead 0 is its unopened default, so it carries no position", () async {
    final Uint8List bytes = await write(const Mihon(), library(step2Index: null));
    check(stored(const Mihon(), bytes, 'Step 2').page).equals(0);
    check(decoded(const Mihon(), bytes, 'Step 2').lastPageIndex).isNull();
  });

  group('each writer stores the core index in its own convention', () {
    for (final BackupFormat format in formats) {
      test(format.alias, () async {
        final Uint8List bytes = await write(format, library(step2Index: displayedPage - 1));
        check(stored(format, bytes, 'Step 2')).equals((page: storedFor(format), completed: false));
        // Completion stays its own flag, apart from the page.
        check(stored(format, bytes, 'Step 1').completed).isTrue();
        check(decoded(format, bytes, 'Step 2').lastPageIndex).equals(displayedPage - 1);
      });
    }
  });

  group('round trip: the reader resumes on the same displayed page', () {
    for (final BackupFormat source in formats) {
      for (final BackupFormat target in formats) {
        if (source.alias == target.alias) continue;
        test('${source.alias} → ${target.alias}', () async {
          final Uint8List input = await write(source, library(step2Index: displayedPage - 1));
          // The input as its app would store page 5.
          check(stored(source, input, 'Step 2').page).equals(storedFor(source));

          final ConvertableBackup decodedInput = switch (source) {
            Aidoku() => AidokuBackup.fromData(input),
            Paperback() => PaperbackBackup.fromData(input),
            _ => TachiBackup.fromData(input),
          };
          final Uint8List output = await write(target, decodedInput.sourceMangaDataEntries.single);

          final ({int? page, bool completed}) step2 = stored(target, output, 'Step 2');
          check(step2).equals((page: storedFor(target), completed: false));
          check(stored(target, output, 'Step 1').completed).isTrue();
          // Aidoku keeps no page for a completed chapter, whatever the source held.
          if (target is Aidoku) check(stored(target, output, 'Step 1').page).isNull();
        });
      }
    }
  });
}
