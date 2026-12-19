import 'dart:io';

import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:logging/logging.dart';
import 'package:mangabackupconverter/src/features/conversion/application/conversion_composition.dart';
import 'package:mangabackupconverter/src/routing/router/router.dart' show rootNavigatorKey;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:riverpod/misc.dart' show Override;
import 'package:source_runtime/source_runtime.dart';
import 'package:source_runtime_flutter/source_runtime_flutter.dart';

final Logger _log = Logger('conversion_bootstrap');

const Duration _defaultInteractionTimeout = Duration(minutes: 5);

/// Starts the current platform's [LocalSourceRuntimes] and returns the
/// Riverpod override wiring `conversionServiceProvider` for the app.
Future<List<Override>> startPlatformConversionOverrides() async {
  try {
    final Directory supportDir = await getApplicationSupportDirectory();
    final storageRoot = Directory(p.join(supportDir.path, 'source_runtimes'))..createSync(recursive: true);

    final SourceOutcome<LocalSourceRuntimes> started;
    if (Platform.isWindows || Platform.isMacOS || Platform.isLinux) {
      started = await DesktopSourceRuntimes.start(
        DesktopConversionConfig(
          storageRoot: storageRoot,
          interactionTimeout: _defaultInteractionTimeout,
          developmentRoot: kDebugMode ? _debugRepoRoot() : null,
          onLog: _log.fine,
        ),
      );
    } else if (Platform.isAndroid) {
      started = await AndroidSourceRuntimes.start(
        AndroidConversionConfig(
          storageRoot: storageRoot,
          interactionTimeout: _defaultInteractionTimeout,
          interactive: true,
          browser: InAppWebViewBrowserConfig(navigatorKey: rootNavigatorKey),
          onLog: _log.fine,
        ),
      );
    } else if (Platform.isIOS) {
      started = await IosSourceRuntimes.start(
        IosConversionConfig(
          storageRoot: storageRoot,
          interactionTimeout: _defaultInteractionTimeout,
          browser: InAppWebViewBrowserConfig(navigatorKey: rootNavigatorKey),
          tachiLimits: const IosTachiLimits(
            supervisor: SupervisorLimits(
              maxConcurrentPackages: 2,
              operationDeadline: Duration(minutes: 2),
              cancelGrace: Duration(seconds: 5),
              interactionTimeout: _defaultInteractionTimeout,
              shutdownGrace: Duration(seconds: 10),
            ),
          ),
          onLog: _log.fine,
        ),
      );
    } else {
      return const <Override>[];
    }

    switch (started) {
      case SourceSuccess<LocalSourceRuntimes>(
        :final LocalSourceRuntimes value,
      ):
        return <Override>[localConversionServiceOverride(value)];
      case SourceFailed<LocalSourceRuntimes>(:final SourceFailure failure):
        _log.warning('Local source runtimes unavailable: ${failure.message}');
        return const <Override>[];
    }
  } on Object catch (e, st) {
    _log.warning('Failed to initialize local source runtimes: $e', e, st);
    return const <Override>[];
  }
}

/// In debug builds only, detects the workspace root from `Directory.current`
/// so `flutter run` on desktop picks up local `installDist` / `desktop_webview`
/// build outputs without requiring `MANGA_BACKUP_CONVERTER_DEV_ROOT`.
Directory? _debugRepoRoot() {
  Directory dir = Directory.current.absolute;
  while (true) {
    if (File(p.join(dir.path, 'pubspec.yaml')).existsSync() &&
        Directory(
          p.join(dir.path, 'tools', 'tachi-source-runner'),
        ).existsSync()) {
      return dir;
    }
    final Directory parent = dir.parent;
    if (parent.path == dir.path) return null;
    dir = parent;
  }
}
