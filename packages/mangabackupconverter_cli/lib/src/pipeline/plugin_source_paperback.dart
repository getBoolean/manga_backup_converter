import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:manga_backup_core/manga_backup_core.dart';
import 'package:paperback_plugin_loader/paperback_plugin_loader.dart';
import 'package:path/path.dart' as p;
import 'package:source_loaders/source_loaders.dart';
import 'package:source_runtime/source_runtime.dart';

export 'package:source_loaders/source_loaders.dart' show PaperbackPluginLoader;

/// Desktop composition for Paperback: runs each admitted bundle in a dedicated
/// QuickJS worker isolate (same model as Aidoku), with [browserPort] serving
/// `executeInWebView` and 0.8 Cloudflare bypasses directly.
PaperbackPluginLoader desktopPaperbackLoader({
  required String cacheRoot,
  required Duration interactionTimeout,
  PluginByteCache? cache,
  void Function(SettingsSnapshot settings)? onSettings,
  void Function(String line)? onLog,
  ExtensionSettingsProvider settingsFor = noExtensionSettings,
  BrowserPort? browserPort,
  http.Client? client,
  http.Client? siteClient,
  PaperbackRuntimeLimits? limits,
  Redactor? redactor,
}) {
  final http.Client httpClient = client ?? http.Client();
  return PaperbackPluginLoader(
    client: httpClient,
    siteClient: siteClient,
    artifacts: ArtifactCache(Directory(p.join(cacheRoot, 'paperback_artifacts'))),
    browserPort: browserPort,
    interactionTimeout: interactionTimeout,
    limits: limits,
    onLog: onLog == null ? null : (String l) => onLog(redactor?.redact(l) ?? l),
    cache: cache,
    onSettings: onSettings,
    settingsFor: settingsFor,
  );
}
