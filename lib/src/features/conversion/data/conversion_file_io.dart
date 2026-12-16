import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:manga_backup_core/manga_backup_core.dart';

/// A backup file chosen by the user on any platform (Desktop, Mobile, Web).
final class PickedBackupFile {
  const PickedBackupFile({required this.name, required this.bytes});

  final String name;
  final Uint8List bytes;
}

/// Opens the platform file picker for supported manga backup files.
Future<PickedBackupFile?> pickBackupFile() async {
  final extensions = <String>[
    for (final String ext in BackupFormat.validExtensions)
      if (ext.startsWith('.')) ext.substring(1) else ext,
    'gz',
  ];
  final XFile? file = await openFile(
    acceptedTypeGroups: <XTypeGroup>[
      XTypeGroup(label: 'Manga backups', extensions: extensions),
      const XTypeGroup(label: 'All files'),
    ],
  );
  if (file == null) return null;
  final Uint8List bytes = await file.readAsBytes();
  return PickedBackupFile(name: file.name, bytes: bytes);
}

/// Saves or downloads [bytes] with [suggestedName]. Returns the saved path or
/// filename, or `null` if the user dismissed the save dialog.
Future<String?> saveConvertedFile({
  required String suggestedName,
  required Uint8List bytes,
}) async {
  final file = XFile.fromData(
    bytes,
    name: suggestedName,
    mimeType: 'application/octet-stream',
  );
  if (kIsWeb) {
    await file.saveTo(suggestedName);
    return suggestedName;
  }
  final FileSaveLocation? location = await getSaveLocation(
    suggestedName: suggestedName,
  );
  if (location == null) return null;
  await file.saveTo(location.path);
  return location.path;
}
