import 'package:manga_backup_core/manga_backup_core.dart';

/// `testOn` for a test that writes [format]: VM only for Mihon.
///
/// The Mihon writer keeps Tachi source IDs (exact int64s such as
/// `2131019126180322627`) as Dart `int`s, which lose precision above 2^53
/// under dart2js. The writer is not reachable on the web: it runs only after a
/// Tachi runtime, and the web app registers no runtime.
String? vmOnlyForMihon(BackupFormat format) => format is Mihon ? 'vm' : null;
