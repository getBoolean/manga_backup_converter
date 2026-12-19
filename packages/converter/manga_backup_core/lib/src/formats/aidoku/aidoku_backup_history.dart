import 'package:dart_mappable/dart_mappable.dart';
import 'package:manga_backup_core/src/common/aidoku_date_time_mapper.dart';

part 'aidoku_backup_history.mapper.dart';

@MappableClass(includeCustomMappers: <MapperBase<Object>>[AidokuDateTimeMapper()], ignoreNull: true)
class AidokuBackupHistory with AidokuBackupHistoryMappable {
  final DateTime dateRead;
  final String sourceId;
  final String chapterId;
  final String mangaId;

  /// Aidoku's saved page: a **1-based page number** (`progress: 6` reopens
  /// on page 6). Aidoku itself writes `-1` for a completed chapter; any value
  /// `<= 0` means no saved position. Convert with [aidokuProgressToPageIndex]
  /// and [aidokuProgressFromPageIndex].
  final int? progress;
  final int? total;
  final bool completed;

  AidokuBackupHistory({
    required this.dateRead,
    required this.sourceId,
    required this.chapterId,
    required this.mangaId,
    required this.progress,
    required this.total,
    required this.completed,
  });

  static const AidokuBackupHistory Function(Map<String, dynamic> map) fromMap = AidokuBackupHistoryMapper.fromMap;
  static const AidokuBackupHistory Function(String json) fromJson = AidokuBackupHistoryMapper.fromJson;
}

/// The core's 0-based page index for an Aidoku [progress] (a 1-based page
/// number); `null` when [progress] carries no position (absent, `0`, or the
/// `-1` Aidoku writes for a completed chapter).
int? aidokuProgressToPageIndex(int? progress) => progress != null && progress > 0 ? progress - 1 : null;

/// The Aidoku `progress` (1-based page number) for a core 0-based [pageIndex];
/// `null` when there is no position.
int? aidokuProgressFromPageIndex(int? pageIndex) => pageIndex == null || pageIndex < 0 ? null : pageIndex + 1;
