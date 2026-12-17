import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:manga_backup_core/manga_backup_core.dart';
import 'package:mangabackupconverter_cli/src/commands/file_stores.dart';
import 'package:mangabackupconverter_cli/src/commands/plugin_cache.dart';
import 'package:mangabackupconverter_cli/src/formats/mangayomi/mangayomi_backup.dart';
import 'package:mangabackupconverter_cli/src/formats/tachimanga/tachi_to_tachimanga.dart';
import 'package:mangabackupconverter_cli/src/formats/tachimanga/tachimanga_backup.dart';
import 'package:mangabackupconverter_cli/src/pipeline/plugin_loader.dart';
import 'package:mangabackupconverter_cli/src/pipeline/plugin_source_paperback.dart';
import 'package:mangabackupconverter_cli/src/pipeline/plugin_source_tachi.dart';
import 'package:source_runtime/source_runtime.dart';

/// The CLI composition root: the portable codecs and writers plus the
/// native-dependent Tachimanga (SQLite) and Mangayomi codecs and the
/// Tachimanga↔Tachi direct converter.
FormatRegistry cliFormatRegistry() => FormatRegistry.portable()
  ..registerCodec(
    const Tachimanga(),
    (Uint8List bytes, {String? name}) => TachimangaBackup.fromData(bytes),
  )
  ..registerCodec(
    const Mangayomi(),
    (Uint8List bytes, {String? name}) async => MangayomiBackup.fromData(bytes),
  )
  ..registerDirectConverter(legacyDirectConvert, targets: const <BackupFormat>[Tachimanga(), Mihon()]);

/// Whether the desktop Tachi worker can be located (no worker is started).
SourceFailure? probeTachiWorker(DesktopTachiRuntime tachi) => tachi.locate().failureOrNull;

/// The desktop source runtimes the CLI registers: Aidoku (WASM worker
/// isolate), Paperback (QuickJS worker isolate), and Tachi (JVM worker).
RuntimeRegistry cliRuntimeRegistry({
  required PluginCache cache,
  required DesktopTachiRuntime tachi,
  required String cacheRoot,
  required Duration interactionTimeout,
  void Function(SettingsSnapshot settings)? onSettings,
  void Function(String line)? onLog,
  SourceFailure? Function()? paperbackProbe,
  SourceFailure? Function()? tachiProbe,
  BrowserPort? browserPort,
  http.Client? paperbackClient,
  http.Client? paperbackSiteClient,
  Redactor? redactor,
}) => RuntimeRegistry(<DestinationRuntime>[
  DestinationRuntime.of(
    SourceEcosystem.aidoku,
    createLoader: (RuntimeContext context) =>
        AidokuPluginLoader(onSettings: onSettings, settingsFor: context.settingsFor, cache: cache),
  ),
  DestinationRuntime.of(
    SourceEcosystem.paperback,
    createLoader: (RuntimeContext context) => desktopPaperbackLoader(
      cacheRoot: cacheRoot,
      cache: cache,
      onSettings: onSettings,
      onLog: onLog,
      settingsFor: context.settingsFor,
      browserPort: browserPort,
      interactionTimeout: interactionTimeout,
      client: paperbackClient,
      siteClient: paperbackSiteClient,
      redactor: redactor,
    ),
    probe: paperbackProbe ?? () => null,
  ),
  DestinationRuntime.of(
    SourceEcosystem.tachi,
    createLoader: (RuntimeContext context) =>
        TachiPluginLoader(runtime: tachi, onSettings: onSettings, settingsFor: context.settingsFor, cache: cache),
    probe: tachiProbe ?? () => probeTachiWorker(tachi),
  ),
]);

/// Publishes to a file through a temporary sibling and an atomic rename;
/// an existing destination is untouched unless the rename succeeds.
final class FileConversionOutput implements ConversionOutput {
  const FileConversionOutput(this.path);

  final String path;

  @override
  Future<void> publish(Uint8List bytes) => writeFileAtomically(path, bytes);
}
