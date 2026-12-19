import 'dart:io';

import 'package:desktop_webview/desktop_webview.dart';
import 'package:path/path.dart' as p;

export 'package:desktop_webview/desktop_webview.dart'
    show locateWebViewHelperManifest, packagedRuntimeDirectory, packagedRuntimeManifestName, packagedTachiManifest;

/// Environment variable naming a development checkout explicitly. Setting it
/// is the only way a compiled CLI uses development build outputs.
const String developmentRootVariable = desktopDevelopmentRootVariable;

/// The repository checkout whose development build outputs
/// (`packages/platforms/desktop_webview/build/helper/`, the Tachi `installDist`) this
/// run may use, or `null` when it may use none.
Directory? developmentRepositoryRoot({String? script, Map<String, String>? environment}) {
  final String? explicit = (environment ?? Platform.environment)[developmentRootVariable];
  if (explicit != null && explicit.isNotEmpty) return Directory(p.normalize(p.absolute(explicit)));
  final String scriptPath = script ?? Platform.script.toFilePath();
  if (p.extension(scriptPath) != '.dart') return null;
  Directory dir = File(scriptPath).absolute.parent;
  while (true) {
    if (_isRepositoryRoot(dir)) return dir;
    final Directory parent = dir.parent;
    if (parent.path == dir.path) return null;
    dir = parent;
  }
}

bool _isRepositoryRoot(Directory dir) =>
    File(p.join(dir.path, 'pubspec.yaml')).existsSync() &&
    File(p.join(dir.path, 'packages', 'converter', 'mangabackupconverter_cli', 'pubspec.yaml')).existsSync();

/// The desktop browser policy of the CLI (delegates to [DesktopBrowserPolicy]).
abstract final class CliBrowserPolicy {
  static const Duration interactionTimeout = DesktopBrowserPolicy.interactionTimeout;
  static const Duration helperStartup = DesktopBrowserPolicy.helperStartup;
  static const Duration helperShutdownGrace = DesktopBrowserPolicy.helperShutdownGrace;
  static const Duration wipeRetry = DesktopBrowserPolicy.wipeRetry;
}

/// The conversion's desktop `BrowserPort`, or `null` with a reason when the
/// helper is not available.
(DesktopBrowserPort?, String?) createCliBrowserPort({
  required bool interactive,
  required Directory dataRoot,
  File? manifest,
  bool offline = false,
  void Function(String line)? onLog,
}) => createDesktopBrowserPort(
  interactive: interactive,
  dataRoot: dataRoot,
  manifest: manifest,
  offline: offline,
  onLog: onLog,
);
