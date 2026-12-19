import 'dart:io';

import 'package:path/path.dart' as p;

export 'package:source_loaders/source_loaders.dart'
    show FileConversionOutput, FileJournalStore, FileTrustStore, writeFileAtomically;

/// The user's configuration directory for this tool (not the shared temp
/// directory, which other users can write and cleaners empty).
String userConfigDirectory() {
  final Map<String, String> env = Platform.environment;
  final String base = Platform.isWindows
      ? env['APPDATA'] ?? p.join(env['USERPROFILE'] ?? '.', 'AppData', 'Roaming')
      : Platform.isMacOS
      ? p.join(env['HOME'] ?? '.', 'Library', 'Application Support')
      : env['XDG_CONFIG_HOME'] ?? p.join(env['HOME'] ?? '.', '.config');
  return p.join(base, 'manga_backup_converter');
}
