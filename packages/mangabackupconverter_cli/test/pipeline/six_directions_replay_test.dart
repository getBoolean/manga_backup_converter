// All six R5 directions through the CLI's real destination runtimes —
// Aidoku (in-process WASM), Paperback (the QuickJS worker, in process) and
// Tachi (the shared JVM worker) — replaying the committed WeebCentral
// captures. Only the opt-in live smoke uses site HTTP. Each run goes through the core
// ConversionJob, which validates the exact published bytes (KTD8).
//
// Restore inputs: with MBC_EXPORT_RESTORE_INPUTS=<dir>, each direction also
// writes its validated output to <dir> (`Mihon-to-Aidoku.aib`, …) and the run
// ends with `<dir>/SHA256SUMS`. Replay only, like every other case here:
//   MBC_EXPORT_RESTORE_INPUTS=/tmp/restore flutter test \
//     packages/mangabackupconverter_cli/test/pipeline/six_directions_replay_test.dart
// The Mihon outputs need the Tachi worker (`./gradlew installDist`).
@TestOn('vm')
@Timeout(Duration(minutes: 20))
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:aidoku_plugin_loader/source_adapter.dart' show AidokuSourceProvider;
import 'package:checks/checks.dart';
import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:manga_backup_core/manga_backup_core.dart';
import 'package:mangabackupconverter_cli/src/commands/conversion_composition.dart';
import 'package:mangabackupconverter_cli/src/pipeline/plugin_loader.dart';
import 'package:mangabackupconverter_cli/src/pipeline/plugin_source_tachi.dart';
import 'package:paperback_plugin_loader/paperback_plugin_loader.dart';
import 'package:paperback_plugin_loader/testing.dart';
import 'package:source_runtime/source_runtime.dart';
import 'package:source_runtime_testing/live_site_client.dart';
import 'package:tachi_plugin_loader/tachi_plugin_loader.dart';
import 'package:tachi_plugin_loader/testing.dart';
import 'package:test/scaffolding.dart';

const String _inkdex = 'https://inkdex.github.io/extensions/0.9/stable/';

final ({TachiWorkerLocation? location, String? skip}) _worker = testWorkerLocation();

Directory _repoDir(String relative) {
  Directory dir = Directory.current.absolute;
  while (!Directory('${dir.path}/$relative').existsSync()) {
    if (dir.parent.path == dir.path) throw StateError('$relative not found');
    dir = dir.parent;
  }
  return Directory('${dir.path}/$relative');
}

File get _weebCentralAix =>
    File('${_repoDir('packages/aidoku_plugin_loader/test/aidoku/fixtures').path}/en.weebcentral-v6.aix');

/// Lists the one fixture `.aix` and loads it through the real Aidoku loader.
final class _AidokuFixtureLoader extends PluginLoader {
  _AidokuFixtureLoader(this.inner);

  final AidokuPluginLoader inner;

  static const entry = AidokuExtensionEntry(
    id: 'en.weebcentral',
    name: 'Weeb Central',
    version: 6,
    iconUrl: '',
    downloadUrl: '',
    // As a repository listing it would publish it; an unrated entry is
    // hidden until the age confirmation.
    contentRating: ContentRatingLevel.safe,
    languages: <String>['en'],
  );

  @override
  Future<List<ExtensionEntry>> fetchExtensionLists(
    List<String> repoUrls, {
    void Function(String)? onWarning,
    RepositoryTrustGate? trust,
  }) async => const <ExtensionEntry>[entry];

  @override
  Future<List<PluginSource>> loadPlugins(
    List<ExtensionEntry> extensions, {
    void Function(int current, int total, String message)? onProgress,
    ConversionOwner? owner,
    void Function(PluginLoadFailure failure)? onFailure,
  }) async => (await inner.loadPluginFromBytes(entry, _weebCentralAix.readAsBytesSync(), owner: owner)).valueOrNull!;
}

/// Serves the pinned inkdex 0.9 catalog and bundles.
http.Client _catalogClient(Directory fixtures) => MockClient((http.Request r) async {
  final url = r.url.toString();
  if (url.startsWith(_inkdex)) {
    final file = File('${fixtures.path}/inkdex-0.9/${url.substring(_inkdex.length)}');
    if (file.existsSync()) return http.Response.bytes(file.readAsBytesSync(), 200);
  }
  return http.Response('not found', 404);
});

/// An input backup of [format] with chapter 1 read, chapter 2 left on its fifth page (index 4) and
/// chapter 3 bookmarked, written by the format's own writer.
Future<Uint8List> _input(BackupFormat format) async {
  final String ecosystem = switch (format) {
    Aidoku() => 'aidoku',
    Paperback() => 'paperback',
    _ => 'tachi',
  };
  final identity = SourceIdentity(
    ecosystem: ecosystem,
    packageId: 'origin',
    sourceId: ecosystem == 'tachi' ? '1234567890123456789' : 'en.origin',
    artifact: const ArtifactBinding(sha256: 'abc', kind: 'test', version: '1'),
  );
  final ref = NativeMangaRef(source: identity, mangaId: 'origin-manga', settingsRevision: 'rev');
  final manga = SourceMangaData(
    details: MangaSearchDetails(title: "ONIMAI - I'm Now Your Sister!"),
    categories: const <String>['Reading'],
    chapters: <SourceChapter>[
      SourceChapter(title: 'Step 1', chapterKey: 'o1', chapterNumber: 1, isRead: true, dateRead: DateTime.utc(2024)),
      SourceChapter(title: 'Step 2', chapterKey: 'o2', chapterNumber: 2, lastPageIndex: 4, totalPages: 18),
      SourceChapter(title: 'Step 3', chapterKey: 'o3', chapterNumber: 3, isBookmarked: true),
    ],
  );
  final MangaMatchConfirmation c =
      MangaMatchConfirmation(
        sourceManga: manga,
        confirmedMatch: PluginSearchResult(ref: ref, title: manga.details.title),
      ).withDestination(
        FetchedManga(
          MangaSnapshot(
            ref: ref,
            metadata: MangaMetadata(title: manga.details.title),
            chapters: <NativeChapter>[
              for (var i = 1; i <= 3; i++)
                NativeChapter(
                  chapterId: 'origin-$i',
                  sourceOrder: 3 - i,
                  chapterNumber: i.toDouble(),
                  title: 'Step $i',
                  language: 'en',
                ),
            ],
          ),
        ),
      );
  return cliFormatRegistry().writerFor(format)!.build(<MangaConversionPlan>[planConversion(c)]).toData();
}

/// Picks WeebCentral, trusts its repository once, confirms the Onimai hit.
SelectionPort _selection() => CallbackSelectionPort(
  onSelectExtensions: (List<ExtensionEntry> e) async =>
      e.where((ExtensionEntry x) => x.id.toLowerCase().contains('weebcentral')).toList(),
  onRepositoryTrust: (_) async => TrustDecision.trustOnce,
  onConfirmMatches: (_, List<SourceMangaData> manga, onSearch, _) async {
    final results = <PluginSearchResult>[];
    await for (final PluginSearchEvent e in onSearch('Onimai')) {
      if (e is PluginSearchResults) results.addAll(e.results);
    }
    final PluginSearchResult hit = results.first;
    return <MangaMatchConfirmation>[MangaMatchConfirmation(sourceManga: manga.single, confirmedMatch: hit)];
  },
  acceptPartial: true,
);

final class _FileOutput implements ConversionOutput {
  _FileOutput(this.file);

  final File file;

  @override
  Future<void> publish(Uint8List bytes) => FileConversionOutput(file.path).publish(bytes);
}

/// Where restore inputs are exported, when asked for.
final String? _exportDir = Platform.environment['MBC_EXPORT_RESTORE_INPUTS'];

/// The restore-input file name for a [source] → [target] output.
String _exportName(BackupFormat source, BackupFormat target) {
  String name(BackupFormat f) => switch (f) {
    Aidoku() => 'Aidoku',
    Paperback() => 'Paperback',
    _ => 'Mihon',
  };
  final String ext = switch (target) {
    Aidoku() => '.aib',
    Paperback() => '.pas4',
    _ => '.tachibk',
  };
  return '${name(source)}-to-${name(target)}$ext';
}

/// The only date in every input: Step 1's read time. Step 2 (left on a page,
/// no read time of its own) gets it through the shared read-time rule, moved
/// one second later to follow reading order: never a sentinel, never the build
/// clock, and strictly newer than the completed chapter, so Paperback 0.8's
/// Read Now (newest marker time wins, ties broken inconsistently) resumes
/// Step 2.
final DateTime _inputRead = DateTime.utc(2024);

/// Checks the per-chapter read times a written backup carries: [completed]
/// for the read chapter, [partial] for the chapter left on a page.
void _checkReadTimes({required DateTime completed, required DateTime partial, required DateTime runStart}) {
  for (final t in <DateTime>[completed, partial]) {
    check(t.millisecondsSinceEpoch).not((Subject<int> it) => it.equals(0));
    // Before the run started: no build clock.
    check(t.isBefore(runStart)).isTrue();
  }
  check(completed.isAtSameMomentAs(_inputRead)).isTrue();
  check(partial.isAtSameMomentAs(_inputRead.add(const Duration(seconds: 1)))).isTrue();
  check(partial.isAfter(completed)).isTrue();
}

void main() {
  final runStart = DateTime.now();
  if (_exportDir case final String dir) {
    tearDownAll(() {
      final List<File> files =
          Directory(dir).listSync().whereType<File>().where((File f) => !f.path.endsWith('SHA256SUMS')).toList()
            ..sort((File a, File b) => a.path.compareTo(b.path));
      File('$dir/SHA256SUMS').writeAsStringSync(
        <String>[
          for (final File f in files) '${sha256.convert(f.readAsBytesSync())}  ${f.uri.pathSegments.last}\n',
        ].join(),
      );
    });
  }

  final Directory paperbackFixtures = _repoDir('fixtures/source_captures/paperback');
  late Directory temp;
  late WorkerSupervisor paperbackSupervisor;
  late DesktopTachiRuntime tachi;
  late List<String> calls;

  setUp(() {
    temp = Directory.systemTemp.createTempSync('u7_six_');
    calls = <String>[];
    paperbackSupervisor = WorkerSupervisor(
      spec: const WorkerSpec(label: 'paperback', executable: 'in-process'),
      limits: const SupervisorLimits(
        maxConcurrentPackages: 1,
        operationDeadline: Duration(minutes: 15),
        cancelGrace: Duration(seconds: 5),
        interactionTimeout: Duration(seconds: 5),
        shutdownGrace: Duration(seconds: 5),
      ),
      launcher: inProcessPaperbackLauncher(
        client: MultiReplayHttpClient.load(<Directory>[Directory('${paperbackFixtures.path}/weebcentral')]),
        limits: PaperbackRuntimeLimits(
          memoryLimitBytes: 256 << 20,
          maxStackBytes: 512 << 10,
          operationDeadline: const Duration(minutes: 15),
          jobSlice: const Duration(milliseconds: 20),
        ),
      ),
    );
    final fetch = FixtureFetch(<FixtureRepository>[
      FixtureRepository(baseUrl: keiyoushiRepository, captures: tachiCaptures()),
    ]);
    tachi = DesktopTachiRuntime(
      locate: () => _worker.location == null
          ? const SourceFailed<TachiWorkerLocation>(RuntimeUnavailableFailure('no test worker'))
          : SourceSuccess<TachiWorkerLocation>(_worker.location!),
      cacheDirectory: Directory('${temp.path}/tachi-artifacts'),
      fetch: fetch.call,
      replay: <String>[for (final TachiCapture c in tachiCaptures()) c.directory.path],
      stateDirectory: (Directory('${temp.path}/tachi-state')..createSync(recursive: true)).path,
    );
  });

  tearDown(() async {
    await paperbackSupervisor.close();
    await deleteTestDirectory(temp);
  });

  /// The desktop runtimes, as the CLI registers them, with replaying backends.
  RuntimeRegistry runtimes({http.Client? liveSite}) => RuntimeRegistry(<DestinationRuntime>[
    DestinationRuntime(
      ecosystem: 'aidoku',
      serves: (BackupFormat f) => f is Aidoku,
      createLoader: (_) {
        calls.add('aidoku');
        final Directory dir = findCaptureDir('aidoku', 'en.weebcentral')!;
        return _AidokuFixtureLoader(
          AidokuPluginLoader(
            providerFactory: () => AidokuSourceProvider(httpClient: liveSite ?? ReplayHttpClient(loadCaptureSet(dir))),
          ),
        );
      },
    ),
    DestinationRuntime(
      ecosystem: 'paperback',
      serves: (BackupFormat f) => f is Paperback,
      createLoader: (_) {
        calls.add('paperback');
        return PaperbackPluginLoader(
          client: _catalogClient(paperbackFixtures),
          artifacts: ArtifactCache(Directory('${temp.path}/pb-cache')),
          worker: (ConversionOwner? owner) async => (await paperbackSupervisor.start()).map((_) => paperbackSupervisor),
        );
      },
    ),
    DestinationRuntime(
      ecosystem: 'tachi',
      serves: (BackupFormat f) => f is Tachiyomi,
      probe: () => probeTachiWorker(tachi),
      createLoader: (_) {
        calls.add('tachi');
        return TachiPluginLoader(runtime: tachi);
      },
    ),
  ]);

  Future<(ConversionResult, Uint8List)> convert(
    BackupFormat source,
    BackupFormat target, {
    http.Client? liveSite,
  }) async {
    final out = File('${temp.path}/out${target.extensions.first}');
    final List<String> repos = switch (target) {
      Paperback() => const <String>[_inkdex],
      Tachiyomi() => <String>[keiyoushiRepository.toString()],
      _ => const <String>['https://aidoku.invalid/index.json'],
    };
    final ConversionResult result =
        await ConversionJob(
          formats: cliFormatRegistry(),
          runtimes: runtimes(liveSite: liveSite),
          onOwnerOpened: tachi.attach,
        ).run(
          ConversionRequest(input: await _input(source), sourceFormat: source, targetFormat: target, repoUrls: repos),
          _FileOutput(out),
          ConversionSession(selection: _selection()),
        );
    final Uint8List published = out.readAsBytesSync();
    check(published).deepEquals(result.draft.bytes);
    check(cliFormatRegistry().writerFor(target)!.validate(published, result.draft.plans)).isEmpty();
    check(calls).deepEquals(<String>[
      switch (target) {
        Aidoku() => 'aidoku',
        Paperback() => 'paperback',
        _ => 'tachi',
      },
    ]);
    // Complete accounting: every state-bearing input chapter has exactly
    // one disposition, and the manga is transferred.
    // (Aidoku and Paperback inputs cannot carry the bookmark, so they hold
    // two state-bearing chapters; Mihon holds three.)
    final int stateful = mergeHistoryIntoChapters(result.input.sourceMangaDataEntries.single).$1
        .where((SourceChapter c) => c.hasReadingState)
        .length;
    check(stateful).equals(source is Tachiyomi ? 3 : 2);
    check(result.report.count(RecordKind.chapterState)).equals(stateful);
    check(result.report.count(RecordKind.manga, RecordDisposition.transferred)).equals(1);
    // WeebCentral's chapters reconcile by number, or by exact title where the
    // Tachi source reports no numbers: all state transfers.
    if (liveSite == null) {
      check(result.report.count(RecordKind.chapterState, RecordDisposition.transferred)).equals(stateful);
    }
    if (_exportDir case final String dir when liveSite == null) {
      File('$dir/${_exportName(source, target)}')
        ..createSync(recursive: true)
        ..writeAsBytesSync(published);
    }
    return (result, published);
  }

  void checkAidoku(Uint8List bytes) {
    final AidokuBackup b = AidokuBackup.fromData(bytes);
    check(b.manga!.single.sourceId).equals('en.weebcentral');
    check(b.chapters!.length).isGreaterThan(0);
    check(b.history).isNotNull().isNotEmpty();
    // Step 2 was left on its fifth page: Aidoku stores the 1-based page number.
    check(b.history!.map((AidokuBackupHistory h) => h.progress).nonNulls).deepEquals(<int>[5]);
    check(b.history!.length).equals(2);
    _checkReadTimes(
      completed: b.history!.singleWhere((AidokuBackupHistory h) => h.completed).dateRead,
      partial: b.history!.singleWhere((AidokuBackupHistory h) => !h.completed).dateRead,
      runStart: runStart,
    );
  }

  void checkPaperback((ConversionResult, Uint8List) conversion) {
    final (ConversionResult result, Uint8List bytes) = conversion;
    final b = PaperbackBackup.fromData(bytes);
    // Paperback 0.9 refuses to refresh a series whose stored tag IDs fall
    // outside its pattern (ios/mihon-to-paperback09-restore-simulator.json).
    // The 0.9 WeebCentral bundle reports its own IDs, so they are written
    // as they are and none is derived.
    final List<PaperbackBackupMangaTag> groups = b.mangaInfo!.single.tags;
    check(groups).isNotEmpty();
    for (final g in groups) {
      check(g.id).matchesPattern(paperbackTagIdPattern);
      check(g.tags).isNotEmpty();
      for (final PaperbackBackupMangaTag t in g.tags) {
        check(t.id).matchesPattern(paperbackTagIdPattern);
      }
    }
    final sourceTagIds = <String>[
      for (final MangaTagGroup g in result.draft.plans.single.confirmation.targetMangaDetails!.tagGroups)
        for (final MangaTag t in g.tags) t.id,
    ];
    check(sourceTagIds).isNotEmpty();
    check(groups.expand((PaperbackBackupMangaTag g) => g.tags).map((PaperbackBackupMangaTag t) => t.id))
        .deepEquals(sourceTagIds);
    check(result.report.notes)
        .not((Subject<Iterable<String>> it) => it.any((Subject<String> n) => n.contains('tag ID')));
    check(b.sourceManga!.single.sourceId).equals('WeebCentral');
    check(b.chapters!.length).isGreaterThan(0);
    check(b.chapterProgressMarker).isNotNull().isNotEmpty();
    // Step 2 was left on its fifth page: Paperback stores the 0-based index.
    final PaperbackBackupChapterProgressMarker partial = b.chapterProgressMarker!.singleWhere(
      (PaperbackBackupChapterProgressMarker m) => !m.completed,
    );
    check(partial.lastPage).equals(4);
    _checkReadTimes(
      completed: b.chapterProgressMarker!.singleWhere((PaperbackBackupChapterProgressMarker m) => m.completed).time,
      partial: partial.time,
      runStart: runStart,
    );
    final Map<String, dynamic> library = PaperbackBackup.fromData(bytes).libraryManga!.single.toMap();
    check(library['lastRead']).isA<num>();
    check(library['lastUpdated']).isA<num>();
  }

  void checkTachi((ConversionResult, Uint8List) conversion) {
    final b = TachiBackup.fromData(conversion.$2);
    final TachiBackupManga m = b.backupManga.single;
    // AE1: the loaded source's exact int64 ID and its own SManga/SChapter URLs.
    final NativeMangaRef ref = conversion.$1.draft.plans.single.confirmation.confirmedMatch!.ref;
    check(m.source.toString()).equals(ref.source.sourceId);
    check(m.url).equals(ref.mangaId);
    check(m.chapters.length).isGreaterThan(0);

    check(m.chapters.where((TachiBackupChapter c) => c.read)).isNotEmpty();
    // Partial progress stays partial (AE2): Step 2's fifth page is index 4.
    // Aidoku/Paperback inputs carry no bookmarks.
    final TachiBackupChapter partial = m.chapters.singleWhere((TachiBackupChapter c) => c.lastPageRead > 0);
    check(partial.lastPageRead).equals(4);
    check(partial.read).isFalse();
    // One history row per opened chapter (Mihon records history when its
    // reader opens a chapter): Step 1 and Step 2, not the bookmark.
    final String completedUrl = m.chapters.singleWhere((TachiBackupChapter c) => c.read).url;
    check(m.history.map((TachiBackupHistory h) => h.url).toSet()).deepEquals(<String>{completedUrl, partial.url});
    DateTime readAt(String url) => DateTime.fromMillisecondsSinceEpoch(
      m.history.singleWhere((TachiBackupHistory h) => h.url == url).lastRead,
      isUtc: true,
    );
    _checkReadTimes(completed: readAt(completedUrl), partial: readAt(partial.url), runStart: runStart);
  }

  test('live WeebCentral search through publication', () async {
    final LiveSiteClient site = await LiveSiteClient.open(Uri.https('weebcentral.com'));
    addTearDown(site.close);
    final (ConversionResult result, Uint8List bytes) = await convert(const Paperback(), const Aidoku(), liveSite: site);
    final FetchedManga fetched = result.draft.plans.single.confirmation.destination!;
    final AidokuBackup backup = AidokuBackup.fromData(bytes);
    check(fetched.chapters).isNotEmpty();
    check(backup.manga!.single.id).equals(fetched.ref.mangaId);
    check(backup.chapters!.map((c) => c.id).toSet())
        .deepEquals(fetched.snapshot.chapters.map((c) => c.chapterId).toSet());
    check(site.sent).isGreaterThan(0);
  }, skip: Platform.environment['MBC_LIVE_SOURCES'] != '1' ? 'opt in with MBC_LIVE_SOURCES=1' : null);

  test('Paperback → Aidoku', () async => checkAidoku((await convert(const Paperback(), const Aidoku())).$2));
  test('Mihon → Aidoku', () async => checkAidoku((await convert(const Mihon(), const Aidoku())).$2));
  test('Aidoku → Paperback', () async => checkPaperback(await convert(const Aidoku(), const Paperback())));
  test('Mihon → Paperback', () async => checkPaperback(await convert(const Mihon(), const Paperback())));
  group('Tachi destination (JVM worker)', skip: _worker.skip, () {
    test('Aidoku → Mihon', () async => checkTachi(await convert(const Aidoku(), const Mihon())));
    test('Paperback → Mihon', () async => checkTachi(await convert(const Paperback(), const Mihon())));
  });
}
