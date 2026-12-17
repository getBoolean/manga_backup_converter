import 'dart:io';

import 'package:desktop_webview/src/artifact_manifest.dart';
import 'package:desktop_webview/src/desktop_browser_port.dart';
import 'package:path/path.dart' as p;

/// The bundle-level manifest's file name (`runtime/runtime-manifest.json`).
const String packagedRuntimeManifestName = 'runtime-manifest.json';

/// Environment variable naming a development checkout explicitly.
const String desktopDevelopmentRootVariable = 'MANGA_BACKUP_CONVERTER_DEV_ROOT';

/// Where a packaged runtime lives relative to [executable]: the `runtime/`
/// directory beside `bin/` or beside the executable itself, or `null` when
/// no [packagedRuntimeManifestName] exists there.
Directory? packagedRuntimeDirectory({String? executable}) {
  final String exeDir = p.dirname(executable ?? Platform.resolvedExecutable);
  for (final candidate in <String>[
    p.join(exeDir, '..', 'runtime'),
    p.join(exeDir, 'runtime'),
    p.join(exeDir, '..', 'Resources', 'runtime'),
  ]) {
    final dir = Directory(p.normalize(candidate));
    if (File(p.join(dir.path, packagedRuntimeManifestName)).existsSync()) return dir;
  }
  return null;
}

/// The packaged Tachi runtime manifest (`runtime/tachi/tachi-runtime.json`),
/// or `null` outside a packaged build.
String? packagedTachiManifest({String? executable}) {
  final Directory? runtime = packagedRuntimeDirectory(executable: executable);
  if (runtime == null) return null;
  final String path = p.join(runtime.path, 'tachi', 'tachi-runtime.json');
  return File(path).existsSync() ? path : null;
}

/// Finds the WebView helper's runtime artifact manifest: [explicit] if given;
/// else the packaged `runtime/desktop_webview/runtime-artifacts.json`; else
/// the development build under [developmentRoot]
/// (`packages/platforms/desktop_webview/build/helper/`).
File? locateWebViewHelperManifest({String? explicit, Directory? developmentRoot, String? executable}) {
  if (explicit != null) return File(explicit);
  final Directory? runtime = packagedRuntimeDirectory(executable: executable);
  if (runtime != null) {
    final packaged = File(p.join(runtime.path, 'desktop_webview', RuntimeArtifactManifest.fileName));
    if (packaged.existsSync()) return packaged;
  }
  if (developmentRoot == null) return null;
  final dev = File(
    p.join(
      developmentRoot.path,
      'packages',
      'platforms',
      'desktop_webview',
      'build',
      'helper',
      RuntimeArtifactManifest.fileName,
    ),
  );
  return dev.existsSync() ? dev : null;
}

/// Default desktop browser timeouts shared by the Flutter app, CLI, and
/// 3rd-party Flutter consumers.
abstract final class DesktopBrowserPolicy {
  /// Default bound on a visible browser interaction (e.g. Cloudflare challenge).
  static const Duration interactionTimeout = Duration(minutes: 5);

  /// How long the helper may take to report ready (including WebView2 init).
  static const Duration helperStartup = Duration(seconds: 60);

  /// How long the helper may take to exit after `shutdown` before being killed.
  static const Duration helperShutdownGrace = Duration(seconds: 10);

  /// Budget for `wipeAllSourceData` retrying a dead helper's data directory
  /// that a terminating WebView2 browser process still holds.
  static const Duration wipeRetry = Duration(seconds: 120);
}

/// Opens a [DesktopBrowserPort] from a verified [manifest], or returns `null`
/// with a human-readable error message when the helper is unavailable.
(DesktopBrowserPort?, String?) createDesktopBrowserPort({
  required bool interactive,
  required Directory dataRoot,
  File? manifest,
  bool offline = false,
  void Function(String line)? onLog,
  Duration startupTimeout = DesktopBrowserPolicy.helperStartup,
  Duration shutdownGrace = DesktopBrowserPolicy.helperShutdownGrace,
  Duration wipeRetry = DesktopBrowserPolicy.wipeRetry,
}) {
  if (manifest == null || !manifest.existsSync()) {
    return (null, 'the desktop WebView helper is not installed (no ${RuntimeArtifactManifest.fileName})');
  }
  final File helper;
  try {
    final RuntimeArtifact? artifact = RuntimeArtifactManifest.load(
      manifest,
    ).findForHost(RuntimeArtifactManifest.webviewHelper);
    if (artifact == null) {
      return (
        null,
        '${manifest.path} lists no helper for ${RuntimeArtifactManifest.hostOs}-${RuntimeArtifactManifest.hostArch}',
      );
    }
    helper = artifact.verifiedFile();
  } on RuntimeArtifactException catch (e) {
    return (null, e.message);
  } on FormatException catch (e) {
    return (null, 'unreadable ${manifest.path}: ${e.message}');
  }
  return (
    DesktopBrowserPort(
      DesktopWebViewConfig(
        helperExecutable: helper,
        dataRoot: dataRoot,
        startupTimeout: startupTimeout,
        shutdownGrace: shutdownGrace,
        allowVisibleWindows: interactive,
        offline: offline,
        onLog: onLog,
        wipeRetry: wipeRetry,
      ),
    ),
    null,
  );
}
