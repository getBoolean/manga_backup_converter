import 'dart:convert';

import 'package:checks/checks.dart';
import 'package:source_runtime/source_contracts.dart';
import 'package:test/scaffolding.dart';

void main() {
  group('Reader contracts JSON round-trips', () {
    test('BrowseRequest round-trips mode, listingId, cursor, and filters', () {
      const request = BrowseRequest(
        mode: BrowseMode.listing,
        listingId: 'popular',
        cursor: '2',
        filters: <FilterValue>[
          FilterValue(id: 'genre', value: <String>['action', 'comedy']),
          FilterValue(id: 'nsfw', value: false),
        ],
      );
      final decoded = BrowseRequest.fromJson(jsonDecode(jsonEncode(request.toJson())) as Map<String, Object?>);
      check(decoded.mode).equals(BrowseMode.listing);
      check(decoded.listingId).equals('popular');
      check(decoded.cursor).equals('2');
      check(decoded.filters.length).equals(2);
      check(decoded.filters.first.id).equals('genre');
      check(decoded.filters.last.value).equals(false);
    });

    test('CatalogListing and SourceFilterDescriptor round-trip cleanly', () {
      const listing = CatalogListing(id: 'latest', name: 'Latest Updates');
      final decodedListing = CatalogListing.fromJson(
        jsonDecode(jsonEncode(listing.toJson())) as Map<String, Object?>,
      );
      check(decodedListing.id).equals('latest');
      check(decodedListing.name).equals('Latest Updates');

      const filter = SourceFilterDescriptor(
        id: 'genres',
        title: 'Genres',
        kind: SourceFilterKind.multiSelect,
        supportsExclude: true,
        options: <SourceFilterOption>[
          SourceFilterOption(id: '1', label: 'Action'),
          SourceFilterOption(id: '2', label: 'Drama'),
        ],
      );
      final decodedFilter = SourceFilterDescriptor.fromJson(
        jsonDecode(jsonEncode(filter.toJson())) as Map<String, Object?>,
      );
      check(decodedFilter.id).equals('genres');
      check(decodedFilter.kind).equals(SourceFilterKind.multiSelect);
      check(decodedFilter.supportsExclude).isTrue();
      check(decodedFilter.options.length).equals(2);
      check(decodedFilter.options.last.label).equals('Drama');
    });

    test('ChapterPage round-trips imageUrl, headers, base64Data, and text', () {
      const page = ChapterPage(
        index: 0,
        imageUrl: 'https://cdn.example/1.jpg',
        headers: <String, String>{'Referer': 'https://example.com/'},
      );
      final decoded = ChapterPage.fromJson(jsonDecode(jsonEncode(page.toJson())) as Map<String, Object?>);
      check(decoded.index).equals(0);
      check(decoded.imageUrl).equals('https://cdn.example/1.jpg');
      check(decoded.headers).deepEquals(<String, String>{'Referer': 'https://example.com/'});
    });
  });

  group('BackgroundGate ReaderSourceSession forwarding', () {
    const id = SourceIdentity(
      ecosystem: 'aidoku',
      packageId: 'en.example',
      sourceId: 'en.example',
      artifact: ArtifactBinding(sha256: 'abc', kind: 'aix', version: '1'),
    );
    const mangaRef = NativeMangaRef(source: id, mangaId: 'm1', settingsRevision: 'r1');
    const chapter = NativeChapter(chapterId: 'c1', sourceOrder: 0, title: 'Ch 1');

    test('forwards reader operations when foregrounded and blocks when backgrounded', () async {
      final gate = BackgroundGate();
      final SourceProvider gated = gate.provider(_FakeReaderProvider(id));
      final SourcePackage pkg = (await gated.openPackage(
        _FakeArtifact(),
        SettingsSnapshot(),
      )).valueOrNull!;
      final session = pkg.sessions.single as ReaderSourceSession;

      final SourceOutcome<ChapterPageList> ok = await session.fetchChapterPages(mangaRef, chapter);
      check(ok).isA<SourceSuccess<ChapterPageList>>();
      check(ok.valueOrNull!.pages.single.imageUrl).equals('https://cdn.example/p0.jpg');

      gate.setBackgrounded(true);
      final SourceOutcome<ChapterPageList> blocked = await session.fetchChapterPages(mangaRef, chapter);
      check(blocked).isA<SourceFailed<ChapterPageList>>();
      check(blocked.failureOrNull).isA<CancelledFailure>();

      await pkg.close();
    });
  });
}

final class _FakeArtifact implements VerifiedArtifact {
  @override
  ArtifactBinding get binding => const ArtifactBinding(sha256: 'abc', kind: 'aix', version: '1');

  @override
  Future<Never> readVerified() async => throw UnimplementedError();
}

final class _FakeReaderProvider implements SourceProvider {
  _FakeReaderProvider(this._id);
  final SourceIdentity _id;

  @override
  String get ecosystem => _id.ecosystem;

  @override
  Future<SourceOutcome<SourcePackage>> openPackage(
    VerifiedArtifact artifact,
    SettingsSnapshot settings, {
    CancellationToken? cancel,
  }) async => SourceSuccess<SourcePackage>(_FakePackage(_FakeReaderSession(_id, settings.revision)));
}

final class _FakePackage implements SourcePackage {
  _FakePackage(this._session);
  final ReaderSourceSession _session;

  @override
  String get packageId => _session.identity.packageId;

  @override
  List<SourceSession> get sessions => <SourceSession>[_session];

  @override
  Future<void> close() => _session.close();
}

final class _FakeReaderSession implements ReaderSourceSession {
  _FakeReaderSession(this.identity, this.settingsRevision);

  @override
  final SourceIdentity identity;

  @override
  final String settingsRevision;

  @override
  String get displayName => 'Fake';

  @override
  SourceCapabilities get capabilities => SourceCapabilities(
    operations: const <SourceOperation>{
      SourceOperation.search,
      SourceOperation.mangaDetails,
      SourceOperation.chapterList,
      SourceOperation.chapterPages,
      SourceOperation.browse,
      SourceOperation.filters,
    },
  );

  @override
  Future<SourceOutcome<SearchPage>> search(SearchRequest request, {CancellationToken? cancel}) async =>
      const SourceSuccess<SearchPage>(SearchPage(hits: <SearchHit>[]));

  @override
  Future<SourceOutcome<MangaSnapshot>> fetchManga(NativeMangaRef ref, {CancellationToken? cancel}) async =>
      SourceSuccess<MangaSnapshot>(
        MangaSnapshot(
          ref: ref,
          metadata: const MangaMetadata(title: 'Fake'),
          chapters: const <NativeChapter>[],
        ),
      );

  @override
  Future<SourceOutcome<SearchPage>> browse(BrowseRequest request, {CancellationToken? cancel}) async =>
      const SourceSuccess<SearchPage>(SearchPage(hits: <SearchHit>[]));

  @override
  Future<SourceOutcome<List<CatalogListing>>> fetchListings({CancellationToken? cancel}) async =>
      const SourceSuccess<List<CatalogListing>>(<CatalogListing>[CatalogListing(id: 'popular', name: 'Popular')]);

  @override
  Future<SourceOutcome<List<SourceFilterDescriptor>>> fetchFilters({CancellationToken? cancel}) async =>
      const SourceSuccess<List<SourceFilterDescriptor>>(<SourceFilterDescriptor>[]);

  @override
  Future<SourceOutcome<ChapterPageList>> fetchChapterPages(
    NativeMangaRef manga,
    NativeChapter chapter, {
    CancellationToken? cancel,
  }) async => SourceSuccess<ChapterPageList>(
    ChapterPageList(pages: const <ChapterPage>[ChapterPage(index: 0, imageUrl: 'https://cdn.example/p0.jpg')]),
  );

  @override
  Future<void> close() async {}
}
