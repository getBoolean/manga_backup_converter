import 'package:flutter/widgets.dart';
import 'package:source_runtime/source_contracts.dart';

/// Platform family hosting a [SourceRuntimeHost].
enum SourceRuntimePlatform { android, ios, desktop, web }

/// Configuration for starting a [SourceRuntimeHost].
///
/// On Web, native source runtimes cannot run in-process; [SourceRuntimeHost.start]
/// returns a [RuntimeUnavailableFailure].
final class SourceRuntimeHostConfig {
  const SourceRuntimeHostConfig({
    this.storageDirectoryPath,
    this.navigatorKey,
    this.interactionTimeout = const Duration(minutes: 5),
    this.allowInteraction = true,
    this.developmentRootPath,
    this.onLog,
  });

  /// App-private directory path for artifact caches and worker state.
  final String? storageDirectoryPath;

  /// Root navigator key whose [Overlay] hosts visible mobile WebView
  /// interactions (e.g. Cloudflare challenges).
  final GlobalKey<NavigatorState>? navigatorKey;

  /// Bound on a visible browser interaction.
  final Duration interactionTimeout;

  /// Whether browser interactions (Cloudflare challenges) may be shown.
  final bool allowInteraction;

  /// Optional monorepo checkout path for desktop development builds.
  final String? developmentRootPath;

  /// Diagnostic log sink (already redacted).
  final void Function(String line)? onLog;
}

/// Unified Flutter entry point for running Aidoku, Paperback, and
/// Tachiyomi/Mihon manga extensions.
final class SourceRuntimeHost {
  SourceRuntimeHost._();

  SourceRuntimePlatform get platform => SourceRuntimePlatform.web;

  BrowserPort? get browserPort => null;

  SourceOutcome<SourceProvider> get aidoku => const SourceFailed<SourceProvider>(
    RuntimeUnavailableFailure('Local source runtimes are not supported on Web'),
  );

  SourceOutcome<SourceProvider> get paperback => const SourceFailed<SourceProvider>(
    RuntimeUnavailableFailure('Local source runtimes are not supported on Web'),
  );

  /// Starts local source runtimes for the current platform.
  static Future<SourceOutcome<SourceRuntimeHost>> start(SourceRuntimeHostConfig config) async {
    return const SourceFailed<SourceRuntimeHost>(
      RuntimeUnavailableFailure('Local source runtimes are not supported on Web'),
    );
  }

  Future<void> close() async {}
}
