import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:checks/checks.dart';
import 'package:manga_backup_core/manga_backup_core.dart';
import 'package:test/scaffolding.dart';

import 'writer_fixtures.dart';

typedef _Built = ({PaperbackBackup backup, ConversionReport report, List<MangaConversionPlan> plans});

void main() {
  const builder = PaperbackBackupBuilder();

  _Built build(
    List<MangaMatchConfirmation> confirmations,
  ) {
    final plans = <MangaConversionPlan>[for (final c in confirmations) planConversion(c)];
    final report = ConversionReport();
    final backup = builder.build(plans, report: report, sourceFormatAlias: 'aidoku') as PaperbackBackup;
    return (backup: backup, report: report, plans: plans);
  }

  test('runtime-native IDs go in their own fields; generated backup-local IDs are distinct from them', () async {
    final MangaMatchConfirmation c = fetchedConfirmation(
      statefulManga(),
      runtimeIdentity('paperback', 'WeebCentral', packageId: 'https://repo.invalid/#WeebCentral'),
      mangaId: '01J76XYF0TGKQ7XJ4XVPV1C0BP',
      chapters: destinationChapters(prefix: 'ch-'),
    );
    final _Built built = build(<MangaMatchConfirmation>[c]);
    final reread = PaperbackBackup.fromData(await built.backup.toData());

    final PaperbackBackupSourceManga sm = reread.sourceManga!.single;
    // The bare runtime source ID, never the `repository#id` package ID.
    check(sm.sourceId).equals('WeebCentral');
    check(sm.mangaId).equals('01J76XYF0TGKQ7XJ4XVPV1C0BP');
    check(sm.id).not((Subject<String> it) => it.equals(sm.mangaId));
    check(sm.id).not((Subject<String> it) => it.contains('handle'));
    check(reread.chapters!.map((PaperbackBackupChapter ch) => ch.chapterId).toSet())
        .deepEquals(<String>{'ch-1', 'ch-2', 'ch-3', 'ch-4'});
    for (final PaperbackBackupChapter ch in reread.chapters!) {
      check(ch.id).not((Subject<String> it) => it.equals(ch.chapterId));
      check(ch.sourceManga.id).equals(sm.id);
    }
    // Deterministic: the same graph gets the same IDs.
    check(paperbackLocalId('source-manga', <String>['WeebCentral', '01J76XYF0TGKQ7XJ4XVPV1C0BP'])).equals(sm.id);
  });

  test('the reference graph resolves: library → source manga → manga info, chapters, progress markers', () async {
    final MangaMatchConfirmation c = fetchedConfirmation(
      statefulManga(),
      runtimeIdentity('paperback', 'WeebCentral'),
      mangaId: 'm1',
      chapters: destinationChapters(prefix: 'ch-'),
    );
    final _Built built = build(<MangaMatchConfirmation>[c]);
    final Uint8List bytes = await built.backup.toData();
    check(builder.validate(bytes, built.plans)).isEmpty();

    final reread = PaperbackBackup.fromData(bytes);
    final PaperbackBackupLibraryManga lib = reread.libraryManga!.single;
    final PaperbackBackupSourceManga sm = reread.sourceManga!.single;
    check(lib.primarySource.id).equals(sm.id);
    check(lib.primarySource.type).equals(PaperbackBackupItemType.sourceMangaV4);
    check(sm.mangaInfo.id).equals(reread.mangaInfo!.single.id);
    final Set<String> chapterIds = reread.chapters!.map((PaperbackBackupChapter ch) => ch.id).toSet();
    for (final PaperbackBackupChapterProgressMarker m in reread.chapterProgressMarker!) {
      check(chapterIds).contains(m.chapter.id);
      check(m.chapter.type).equals(PaperbackBackupItemType.chapterV4);
    }
    // The core's own reader follows the same links back to the library entry.
    final SourceMangaData back = reread.sourceMangaDataEntries.single;
    check(back.sourceId).equals('WeebCentral');
    check(back.sourceMangaKey).equals('m1');
    check(back.categories).deepEquals(<String>['Reading', 'Favourites']);
  });

  test('partial progress, completion, dates and categories transfer; bookmarks and tracking are reported', () async {
    final MangaMatchConfirmation c = fetchedConfirmation(
      statefulManga(),
      runtimeIdentity('paperback', 'WeebCentral'),
      mangaId: 'm1',
      chapters: destinationChapters(prefix: 'ch-'),
    );
    final _Built built = build(<MangaMatchConfirmation>[c]);
    final reread = PaperbackBackup.fromData(await built.backup.toData());
    final List<SourceChapter> state = reread.sourceMangaDataEntries.single.chapters
        .where((SourceChapter ch) => ch.hasReadingState)
        .toList();
    final SourceChapter one = state.firstWhere((SourceChapter ch) => ch.chapterKey == 'ch-1');
    final SourceChapter two = state.firstWhere((SourceChapter ch) => ch.chapterKey == 'ch-2');
    check(one.isRead).isTrue();
    check(one.dateRead).equals(DateTime.utc(2024, 3));
    // Partial progress stays partial, never completed (AE2).
    check(two.isRead).isFalse();
    check(two.lastPageIndex).equals(5);
    check(two.totalPages).equals(20);
    check(state.length).equals(2);
    final PaperbackBackupLibraryManga lib = reread.libraryManga!.single;
    check(lib.dateBookmarked).equals(DateTime.utc(2024, 1, 2));
    check(lib.lastRead).equals(DateTime.utc(2024, 3, 4));

    final ConversionReport r = built.report;
    check(r.count(RecordKind.chapterState, RecordDisposition.transferred)).equals(3);
    check(r.where(RecordKind.field, RecordDisposition.unrepresentable).single.subject).contains('bookmark');
    check(r.where(RecordKind.tracking, RecordDisposition.unrepresentable)).length.equals(1);
    check(r.count(RecordKind.manga, RecordDisposition.transferred)).equals(1);
  });

  test('validation rejects a graph with a dangling reference or state on a non-fetched chapter', () async {
    final MangaMatchConfirmation c = fetchedConfirmation(
      statefulManga(),
      runtimeIdentity('paperback', 'WeebCentral'),
      mangaId: 'm1',
      chapters: destinationChapters(prefix: 'ch-'),
    );
    final _Built built = build(<MangaMatchConfirmation>[c]);
    final PaperbackBackup b = built.backup;
    final dangling = PaperbackBackup(
      mangaInfo: b.mangaInfo,
      sourceManga: b.sourceManga,
      chapters: b.chapters,
      libraryManga: b.libraryManga,
      chapterProgressMarker: <PaperbackBackupChapterProgressMarker>[
        PaperbackBackupChapterProgressMarker(
          totalPages: 0,
          completed: true,
          chapter: PaperbackBackupItemReference(type: PaperbackBackupItemType.chapterV4, id: 'missing'),
          lastPage: 0,
          time: DateTime.utc(2024),
          hidden: false,
        ),
      ],
    );
    check(builder.validate(await dangling.toData(), built.plans)).any((Subject<String> it) => it.contains('dangling'));

    // The same graph validated against a plan whose runtime returned other
    // chapters: every written chapter is flagged.
    final MangaMatchConfirmation other = fetchedConfirmation(
      statefulManga(),
      runtimeIdentity('paperback', 'WeebCentral'),
      mangaId: 'm1',
      chapters: destinationChapters(prefix: 'other-'),
    );
    check(builder.validate(await b.toData(), <MangaConversionPlan>[planConversion(other)]))
        .any((Subject<String> it) => it.contains('not returned by the destination runtime'));
    check(builder.validate(Uint8List.fromList(<int>[1, 2, 3]), built.plans)).any(
      (Subject<String> it) => it.contains('no __MANGA_INFO_V4 entry'),
    );
  });

  group('Paperback 0.8.11 restore shape', () {
    Map<String, Map<String, dynamic>> entries(Uint8List bytes) => <String, Map<String, dynamic>>{
      for (final ArchiveFile f in ZipDecoder().decodeBytes(bytes).files)
        f.name: jsonDecode(utf8.decode(f.content)) as Map<String, dynamic>,
    };

    Uint8List zip(Map<String, Map<String, dynamic>> json) {
      final archive = Archive();
      for (final MapEntry<String, Map<String, dynamic>> e in json.entries) {
        archive.addFile(ArchiveFile.string(e.key, jsonEncode(e.value)));
      }
      return ZipEncoder().encodeBytes(archive);
    }

    PaperbackBackupLibraryManga libraryOf(Map<String, Map<String, dynamic>> json) =>
        PaperbackBackupLibraryManga.fromMap(json['__LIBRARY_MANGA_V4']!.values.single as Map<String, dynamic>);

    SourceMangaData undated({DateTime? dateAdded, bool read = true}) => SourceMangaData(
      details: MangaSearchDetails(title: 'Onimai'),
      dateAdded: dateAdded,
      chapters: <SourceChapter>[
        SourceChapter(
          title: 'One',
          chapterKey: 's1',
          chapterNumber: 1,
          isRead: read,
          dateRead: read ? DateTime.utc(2024, 3) : null,
        ),
        SourceChapter(
          title: 'Two',
          chapterKey: 's2',
          chapterNumber: 2,
          isRead: read,
          dateRead: read ? DateTime.utc(2024, 5) : null,
        ),
      ],
    );

    Future<(Map<String, Map<String, dynamic>>, ConversionReport, Uint8List)> written(
      SourceMangaData manga, {
      PaperbackBackupBuilder writer = builder,
    }) async {
      final MangaMatchConfirmation c = fetchedConfirmation(
        manga,
        runtimeIdentity('paperback', 'WeebCentral'),
        mangaId: 'm1',
        chapters: destinationChapters(prefix: 'ch-'),
      );
      final plans = <MangaConversionPlan>[planConversion(c)];
      final report = ConversionReport();
      final Uint8List bytes = await writer.build(plans, report: report).toData();
      check(writer.validate(bytes, plans)).isEmpty();
      return (entries(bytes), report, bytes);
    }

    test('library dates are always written; additionalInfo values are strings; no "null" string', () async {
      final (Map<String, Map<String, dynamic>> json, ConversionReport report, Uint8List bytes) = await written(
        statefulManga(),
      );
      final lib = json['__LIBRARY_MANGA_V4']!.values.single as Map<String, dynamic>;
      check(lib['lastRead']).isA<num>().equals(PaperbackDateCodec.encode(DateTime.utc(2024, 3, 4)));
      check(lib['dateBookmarked']).isA<num>();
      check(lib['lastUpdated']).isA<num>();
      final info =
          (json['__MANGA_INFO_V4']!.values.single as Map<String, dynamic>)['additionalInfo'] as Map<String, dynamic>;
      check(info.keys.toSet()).deepEquals(PaperbackBackupMangaAdditionalInfo.requiredKeys.toSet());
      check(info.values).every((Subject<Object?> it) => it.isA<String>());
      check(jsonEncode(json)).not((Subject<String> it) => it.contains('"null"'));
      check(paperbackArchiveShapeProblems(bytes)).isEmpty();
      // statefulManga has its own last-read date but no last-updated date.
      check(report.notes).any((Subject<String> it) => it.contains('no last-updated date'));
      check(report.notes).not((Subject<Iterable<String>> it) => it.any((Subject<String> n) => n.contains('last-read')));
    });

    test('missing dates fall back: last read to the latest chapter read, else the date added', () async {
      final (Map<String, Map<String, dynamic>> json, ConversionReport report, _) = await written(
        undated(dateAdded: DateTime.utc(2023, 6)),
      );
      check(libraryOf(json).lastRead).equals(DateTime.utc(2024, 5));
      check(libraryOf(json).lastUpdated).equals(DateTime.utc(2023, 6));
      check(report.notes).any((Subject<String> it) => it.contains('1 manga have no last-read date'));
      check(report.notes).any((Subject<String> it) => it.contains('1 manga have no last-updated date'));

      final (Map<String, Map<String, dynamic>> unread, _, _) = await written(
        undated(dateAdded: DateTime.utc(2023, 6), read: false),
      );
      check(libraryOf(unread).lastRead).equals(DateTime.utc(2023, 6));
    });

    test('with no source date at all, the build clock is written', () async {
      final clock = DateTime.utc(2026, 12);
      final (Map<String, Map<String, dynamic>> json, _, _) = await written(
        undated(read: false),
        writer: PaperbackBackupBuilder(clock: () => clock),
      );
      check(libraryOf(json).lastRead).equals(clock);
      check(libraryOf(json).lastUpdated).equals(clock);
      check(libraryOf(json).dateBookmarked).equals(clock);
    });

    test("the source's own dates are written without a note", () async {
      final manga = SourceMangaData(
        details: MangaSearchDetails(title: 'Onimai'),
        lastRead: DateTime.utc(2024, 2),
        lastUpdated: DateTime.utc(2024, 4),
        chapters: <SourceChapter>[SourceChapter(title: 'One', chapterKey: 's1', chapterNumber: 1, isRead: true)],
      );
      final (Map<String, Map<String, dynamic>> json, ConversionReport report, Uint8List bytes) = await written(manga);
      check(libraryOf(json).lastRead).equals(DateTime.utc(2024, 2));
      check(libraryOf(json).lastUpdated).equals(DateTime.utc(2024, 4));
      check(
        report.notes,
      ).not((Subject<Iterable<String>> it) => it.any((Subject<String> n) => n.contains('manga have no last-')));
      // The read chapter has no read time of its own: the manga's last-read
      // date stands in for it (the shared rule), with a note.
      check(PaperbackBackup.fromData(bytes).chapterProgressMarker!.single.time).equals(DateTime.utc(2024, 2));
      check(report.notes).any((Subject<String> it) => it.contains("the manga's last-read date is written"));
    });

    test('validation rejects what Paperback 0.8.11 refused: null/missing dates, null additionalInfo, "null"', () async {
      final MangaMatchConfirmation c = fetchedConfirmation(
        statefulManga(),
        runtimeIdentity('paperback', 'WeebCentral'),
        mangaId: 'm1',
        chapters: destinationChapters(prefix: 'ch-'),
      );
      final plans = <MangaConversionPlan>[planConversion(c)];
      final Map<String, Map<String, dynamic>> json = entries(await builder.build(plans).toData());
      final lib = json['__LIBRARY_MANGA_V4']!.values.single as Map<String, dynamic>;
      lib['lastRead'] = null;
      lib.remove('lastUpdated');
      final info = json['__MANGA_INFO_V4']!.values.single as Map<String, dynamic>;
      (info['additionalInfo'] as Map<String, dynamic>)['users'] = null;
      info['desc'] = 'null';

      final List<String> problems = builder.validate(zip(json), plans);
      check(problems).any((Subject<String> it) => it.contains('lastRead is null, not a date'));
      check(problems).any((Subject<String> it) => it.contains('lastUpdated is missing, not a date'));
      check(problems).any((Subject<String> it) => it.contains('additionalInfo.users is null, not a string'));
      check(problems).any((Subject<String> it) => it.contains('.desc is the string "null"'));
    });
  });

  group('Paperback 0.9 tag IDs', () {
    Future<(List<PaperbackBackupMangaTag>, ConversionReport, Uint8List)> tagsOf({
      List<String> tags = const <String>[],
      List<MangaTagGroup> tagGroups = const <MangaTagGroup>[],
    }) async {
      final MangaMatchConfirmation c = fetchedConfirmation(
        statefulManga(),
        runtimeIdentity('paperback', 'WeebCentral'),
        mangaId: 'm1',
        chapters: destinationChapters(prefix: 'ch-'),
        tags: tags,
        tagGroups: tagGroups,
      );
      final plans = <MangaConversionPlan>[planConversion(c)];
      final report = ConversionReport();
      final Uint8List bytes = await builder.build(plans, report: report).toData();
      check(builder.validate(bytes, plans)).isEmpty();
      return (PaperbackBackup.fromData(bytes).mangaInfo!.single.tags, report, bytes);
    }

    Iterable<(String, String)> pairs(PaperbackBackupMangaTag group) =>
        group.tags.map((PaperbackBackupMangaTag t) => (t.id, t.label));

    test("the source's own group and tag IDs are written, without a note", () async {
      final (List<PaperbackBackupMangaTag> groups, ConversionReport report, _) = await tagsOf(
        tags: const <String>['Gender Bender', 'Slice of Life'],
        tagGroups: <MangaTagGroup>[
          MangaTagGroup(
            id: 'included_tag',
            title: 'Genres',
            tags: const <MangaTag>[
              MangaTag(id: 'Gender_Bender', title: 'Gender Bender'),
              MangaTag(id: 'slice-of-life', title: 'Slice of Life'),
            ],
          ),
        ],
      );
      final PaperbackBackupMangaTag group = groups.single;
      check(group.id).equals('included_tag');
      check(group.label).equals('Genres');
      check(pairs(group)).deepEquals(<(String, String)>[
        ('Gender_Bender', 'Gender Bender'),
        ('slice-of-life', 'Slice of Life'),
      ]);
      check(report.notes)
          .not((Subject<Iterable<String>> it) => it.any((Subject<String> n) => n.contains('tag ID(s) were derived')));
    });

    test('a source ID Paperback 0.9 refuses is replaced by one derived from the name', () async {
      final (List<PaperbackBackupMangaTag> groups, ConversionReport report, _) = await tagsOf(
        tagGroups: <MangaTagGroup>[
          MangaTagGroup(
            id: 'genres group',
            title: 'Genres',
            tags: const <MangaTag>[
              // A 0.8 bundle never checked its IDs.
              MangaTag(id: 'Gender Bender', title: 'Gender Bender'),
              MangaTag(id: 'action', title: 'Action'),
            ],
          ),
        ],
      );
      check(groups.single.id).equals('Genres');
      check(pairs(groups.single))
          .deepEquals(<(String, String)>[('Gender_Bender', 'Gender Bender'), ('action', 'Action')]);
      check(report.notes).any((Subject<String> it) => it.startsWith('1 tag ID(s) were derived'));
    });

    test('with names only, IDs are derived: spaces, punctuation, non-ASCII, duplicates', () async {
      final (List<PaperbackBackupMangaTag> groups, ConversionReport report, _) = await tagsOf(
        tags: const <String>[
          'Gender Bender',
          "Boys' Love",
          'Sci-Fi (Space) [4-koma] @home v1.0',
          'Shōnen',
          'Shonen',
          '恋愛',
          'Gender Bender',
          'Gender/Bender',
        ],
      );
      final PaperbackBackupMangaTag group = groups.single;
      check(group.id).equals('tags');
      check(group.label).equals('Tags');
      check(pairs(group)).deepEquals(<(String, String)>[
        ('Gender_Bender', 'Gender Bender'),
        ('Boys_Love', "Boys' Love"),
        ('Sci-Fi_(Space)_[4-koma]_@home_v1.0', 'Sci-Fi (Space) [4-koma] @home v1.0'),
        ('Shnen', 'Shōnen'),
        ('Shonen', 'Shonen'),
        // A repeated name is written once; '恋愛' derives nothing and is left
        // out.
        ('GenderBender', 'Gender/Bender'),
      ]);
      check(report.notes).any(
        (Subject<String> it) => it.equals(
          '6 tag ID(s) were derived from the tag name and 1 tag(s) with no usable name were left out: the '
          'destination source reported no tag ID Paperback 0.9 accepts (letters, digits and ._-@()[] only), and 0.9 '
          'refuses to refresh a series with any other',
        ),
      );
    });

    test('derived IDs stay unique within a group', () async {
      final (List<PaperbackBackupMangaTag> groups, _, _) = await tagsOf(
        tags: const <String>['Ré', 'R', 'Rè', 'R_2'],
      );
      check(pairs(groups.single)).deepEquals(<(String, String)>[
        ('R', 'Ré'),
        ('R_2', 'R'),
        ('R_3', 'Rè'),
        ('R_2_2', 'R_2'),
      ]);
    });

    test('a group with no usable tag is left out; no tags write no group', () async {
      final (List<PaperbackBackupMangaTag> none, ConversionReport report, _) = await tagsOf();
      check(none).isEmpty();
      check(report.notes)
          .not((Subject<Iterable<String>> it) => it.any((Subject<String> n) => n.contains('tag ID(s) were derived')));
      final (List<PaperbackBackupMangaTag> onlyNonAscii, _, _) = await tagsOf(tags: const <String>['恋愛']);
      check(onlyNonAscii).isEmpty();
    });

    test('validation rejects a tag or group ID Paperback 0.9 refuses', () async {
      final (_, _, Uint8List bytes) = await tagsOf(tags: const <String>['Gender Bender']);
      final Archive archive = ZipDecoder().decodeBytes(bytes);
      final out = Archive();
      for (final ArchiveFile f in archive.files) {
        String text = utf8.decode(f.content);
        if (f.name == '__MANGA_INFO_V4') {
          text = text.replaceAll('"Gender_Bender"', '"Gender Bender"').replaceAll('"id":"tags"', '"id":"tag group"');
        }
        out.addFile(ArchiveFile.string(f.name, text));
      }
      final List<String> problems = paperbackArchiveShapeProblems(ZipEncoder().encodeBytes(out));
      check(problems)
          .any((Subject<String> it) => it.endsWith("tags[0].tags[0].id 'Gender Bender' is not a valid tag ID"));
      check(problems).any((Subject<String> it) => it.endsWith("tags[0].id 'tag group' is not a valid tag ID"));
      check(problems.length).equals(2);
      check(paperbackTagIdPattern.hasMatch('Gender_Bender')).isTrue();
      check(paperbackTagIdPattern.hasMatch('Gender%20Bender')).isFalse();
      check(paperbackTagIdPattern.hasMatch('')).isFalse();
    });
  });
}
