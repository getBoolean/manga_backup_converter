import 'package:dart_mappable/dart_mappable.dart';
import 'package:manga_backup_core/src/common/paperback_date_time_mapper.dart';
import 'package:manga_backup_core/src/common/seconds_epoc_date_time_mapper.dart';
import 'package:manga_backup_core/src/formats/paperback/paperback_backup_item_reference.dart';
import 'package:manga_backup_core/src/formats/paperback/paperback_backup_library_tab.dart';

part 'paperback_backup_library_manga.mapper.dart';

@MappableClass(includeCustomMappers: <MapperBase<Object>>[SecondsEpochDateTimeMapper()])
class PaperbackBackupLibraryManga with PaperbackBackupLibraryMangaMappable {
  final List<PaperbackBackupLibraryTab> libraryTabs;

  /// Required by Paperback 0.8.11's decoder (a JSON `null` fails the
  /// restore); nullable here only so older archives still decode.
  @MappableField(hook: PaperbackDateHook())
  final DateTime? lastRead;

  /// Required by Paperback 0.8.11's decoder (a missing key fails the
  /// restore); nullable here only so older archives still decode.
  @MappableField(hook: PaperbackDateHook())
  final DateTime? lastUpdated;
  final PaperbackBackupItemReference primarySource;
  @MappableField(hook: PaperbackDateHook())
  final DateTime? dateBookmarked;
  final List<PaperbackBackupItemReference> trackedSources;
  final String id;
  final List<PaperbackBackupItemReference> secondarySources;

  PaperbackBackupLibraryManga({
    required this.libraryTabs,
    required this.lastRead,
    required this.primarySource,
    required this.dateBookmarked,
    required this.trackedSources,
    required this.id,
    required this.secondarySources,
    this.lastUpdated,
  });

  static const PaperbackBackupLibraryManga Function(Map<String, dynamic> map) fromMap =
      PaperbackBackupLibraryMangaMapper.fromMap;
  static const PaperbackBackupLibraryManga Function(String json) fromJson = PaperbackBackupLibraryMangaMapper.fromJson;
}
