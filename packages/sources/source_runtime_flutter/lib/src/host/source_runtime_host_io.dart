import 'dart:io';
import 'dart:typed_data';

import 'package:aidoku_plugin_loader/source_adapter.dart' show AidokuSourceProvider;
import 'package:desktop_webview/desktop_webview.dart';
import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;
import 'package:paperback_plugin_loader/paperback_plugin_loader.dart';
import 'package:path/path.dart' as p;
import 'package:source_runtime/source_runtime.dart';
import 'package:source_runtime_android/source_runtime_android.dart';
import 'package:source_runtime_flutter/src/browser/in_app_webview_browser_port.dart';
import 'package:source_runtime_ios/source_runtime_ios.dart';
import 'package:tachi_plugin_loader/tachi_plugin_loader.dart';

/// Platform family hosting a [SourceRuntimeHost].
enum SourceRuntimePlatform { android, ios, desktop, web }

/// Configuration for starting a [SourceRuntimeHost] in a Flutter app.
///
/// Designed for 3rd-party Flutter apps (e.g. manga readers) that want to run
/// Aidoku, Paperback, and Tachiyomi/Mihon extensions without wiring each
/// platform backend by hand.
final class SourceRuntimeHostConfig {
  SourceRuntimeHostConfig({
    required this.storageDirectoryPath,
    this.navigatorKey,
    this.interactionTimeout = const Duration(minutes: 5),
    this.allowInteraction = true,
    this.developmentRootPath,
    this.tachiManifestPath,
    this.webviewManifestPath,
    this.client,
    this.paperbackTrust,
    this.tachiPolicy = const TachiArtifactPolicy(),
    this.paperbackLimits,
    this.iosTachiSupervisorLimits = const SupervisorLimits(
      maxConcurrentPackages: 2,
      operationDeadline: Duration(minutes: 2),
      cancelGrace: Duration(seconds: 5),
      interactionTimeout: Duration(minutes: 5),
      shutdownGrace: Duration(seconds: 10),
    ),
    this.onLog,
    Redactor? redactor,
  }) : redactor = redactor ?? Redactor();

  /// App-private directory path for artifact caches and worker state
  /// (for example `p.join((await getApplicationSupportDirectory()).path, 'source_runtimes')`).
  final String storageDirectoryPath;

  /// Root navigator key whose [Overlay] hosts visible mobile WebView
  /// interactions (e.g. Cloudflare challenges). Required for interactive
  /// challenges on Android and iOS.
  final GlobalKey<NavigatorState>? navigatorKey;

  /// Bound on a visible browser interaction.
  final Duration interactionTimeout;

  /// Whether browser interactions (Cloudflare challenges) may be presented.
  final bool allowInteraction;

  /// Optional monorepo checkout path for desktop development builds.
  final String? developmentRootPath;

  /// Explicit path to a desktop `tachi-runtime.json`, if not using packaged discovery.
  final String? tachiManifestPath;

  /// Explicit path to a desktop `runtime-artifacts.json`, if not using packaged discovery.
  final String? webviewManifestPath;

  /// Optional HTTP client for catalog/artifact fetches and source traffic.
  final http.Client? client;

  /// Optional trust check for Paperback repositories; defaults to admitting
  /// user-selected repositories when omitted.
  final PaperbackTrustCheck? paperbackTrust;

  /// Artifact trust/signature policy for Tachi extensions.
  final TachiArtifactPolicy tachiPolicy;

  /// Optional QuickJS limits for Paperback worker isolates.
  final PaperbackRuntimeLimits? paperbackLimits;

  /// Supervisor limits for Tachi on iOS.
  final SupervisorLimits iosTachiSupervisorLimits;

  /// Diagnostic log sink (already redacted).
  final void Function(String line)? onLog;

  /// Redactor shared across logs and failures.
  final Redactor redactor;
}

/// Unified Flutter entry point for running Aidoku, Paperback, and
/// Tachiyomi/Mihon manga extensions across Android, iOS, and Desktop.
final class SourceRuntimeHost {
  SourceRuntimeHost._(
    this._onClose,
    this._openTachi, {
    required this.platform,
    required this.config,
    required this.aidoku,
    required this.paperback,
    required this.browserPort,
    required this.browserUnavailable,
    required this.redactor,
  });

  /// The detected host platform.
  final SourceRuntimePlatform platform;

  /// Configuration used to start this host.
  final SourceRuntimeHostConfig config;

  /// Aidoku [SourceProvider], or a typed failure if unavailable.
  final SourceOutcome<SourceProvider> aidoku;

  /// Paperback [SourceProvider], or a typed failure if unavailable.
  final SourceOutcome<SourceProvider> paperback;

  /// Active browser port for WebView/Cloudflare interactions, or `null`.
  final BrowserPort? browserPort;

  /// Why [browserPort] is `null`, if unavailable.
  final SourceFailure? browserUnavailable;

  /// Shared secret redactor.
  final Redactor redactor;

  final Future<void> Function() _onClose;
  final SourceOutcome<TachiRuntime> Function() _openTachi;

  TachiRuntime? _tachi;

  /// Opens (or returns the cached) [TachiRuntime] for this host.
  SourceOutcome<TachiRuntime> openTachi() {
    final TachiRuntime? existing = _tachi;
    if (existing != null) return SourceSuccess<TachiRuntime>(existing);
    final SourceOutcome<TachiRuntime> opened = _openTachi();
    _tachi = opened.valueOrNull;
    return opened;
  }

  /// Starts local source runtimes for the current platform (Desktop, Android, or iOS).
  static Future<SourceOutcome<SourceRuntimeHost>> start(SourceRuntimeHostConfig config) async {
    final storageRoot = Directory(config.storageDirectoryPath)..createSync(recursive: true);
    final http.Client client = config.client ?? http.Client();
    final ownsClient = config.client == null;
    void log(String line) => config.onLog?.call(config.redactor.redact(line));
    Future<Uint8List> tachiFetch(Uri url) async {
      final http.Response response = await client.get(url);
      if (response.statusCode != 200) {
        throw HttpException('HTTP ${response.statusCode}', uri: url);
      }
      return response.bodyBytes;
    }

    if (Platform.isWindows || Platform.isMacOS || Platform.isLinux) {
      return _startDesktop(config, storageRoot, client, ownsClient, tachiFetch, log);
    }
    if (Platform.isAndroid) {
      return _startAndroid(config, storageRoot, client, ownsClient, tachiFetch, log);
    }
    if (Platform.isIOS) {
      return _startIos(config, storageRoot, client, ownsClient, tachiFetch, log);
    }
    if (ownsClient) client.close();
    return SourceFailed<SourceRuntimeHost>(
      RuntimeUnavailableFailure('Unsupported platform: ${Platform.operatingSystem}'),
    );
  }

  static PaperbackTrustCheck _trustOf(SourceRuntimeHostConfig config) =>
      config.paperbackTrust ?? (Uri repository, String fingerprint) async => null;

  static Future<SourceOutcome<SourceRuntimeHost>> _startDesktop(
    SourceRuntimeHostConfig config,
    Directory storageRoot,
    http.Client client,
    bool ownsClient,
    TachiFetch tachiFetch,
    void Function(String) log,
  ) async {
    final String? envRoot = Platform.environment[desktopDevelopmentRootVariable];
    final Directory? devRoot = config.developmentRootPath != null
        ? Directory(config.developmentRootPath!)
        : (envRoot != null && envRoot.isNotEmpty ? Directory(p.normalize(p.absolute(envRoot))) : null);

    final File? webviewManifest = locateWebViewHelperManifest(
      explicit: config.webviewManifestPath,
      developmentRoot: devRoot,
    );
    final (DesktopBrowserPort? browser, String? browserErr) = createDesktopBrowserPort(
      interactive: config.allowInteraction,
      dataRoot: Directory(p.join(storageRoot.path, 'webview_data')),
      manifest: webviewManifest,
      onLog: log,
    );
    final SourceFailure? browserUnavailable = browserErr == null ? null : RuntimeUnavailableFailure(browserErr);

    final PaperbackRuntimeLimits limits = config.paperbackLimits ?? await PaperbackRuntimeLimits.forCurrentDevice();
    final aidoku = SourceSuccess<SourceProvider>(AidokuSourceProvider());
    final paperback = SourceSuccess<SourceProvider>(
      PaperbackSourceProvider(
        client: client,
        cache: ArtifactCache(Directory(p.join(storageRoot.path, 'paperback_artifacts'))),
        trust: _trustOf(config),
        browserPort: browser,
        interactionTimeout: config.interactionTimeout,
        limits: limits,
        onLog: log,
      ),
    );

    ConversionRuntimeScope? tachiScope;
    SourceOutcome<TachiRuntime> openTachi() {
      final String? manifestPath = config.tachiManifestPath ?? packagedTachiManifest();
      switch (TachiWorkerLocation.resolve(manifestPath: manifestPath, developmentRoot: devRoot)) {
        case SourceFailed<TachiWorkerLocation>(:final SourceFailure failure):
          return SourceFailed<TachiRuntime>(failure);
        case SourceSuccess<TachiWorkerLocation>(value: final TachiWorkerLocation location):
          late final TachiRuntime tachiRuntime;
          final stateDir = Directory(p.join(storageRoot.path, 'tachi_state'))..createSync(recursive: true);
          final scope = ConversionRuntimeScope(
            workerSpec: location.spec(
              stateDirectory: stateDir.path,
              browser: browser != null,
              interactiveChallenges: config.allowInteraction && browser != null ? config.interactionTimeout : null,
            ),
            limits: AdoptWorkerLimits(
              handshakeDeadline: location.handshakeDeadline,
              interactionTimeout: config.interactionTimeout,
            ),
            onLog: log,
            redactor: config.redactor,
            browserPort: browser,
            resolveBrowserSource: (String? packageId, String sourceId) =>
                tachiRuntime.browserIdentity(packageId, sourceId),
          );
          tachiScope = scope;
          tachiRuntime = TachiRuntime.cached(
            worker: scope.worker,
            cache: ArtifactCache(Directory(p.join(storageRoot.path, 'tachi_artifacts'))),
            fetch: tachiFetch,
            policy: config.tachiPolicy,
          );
          return SourceSuccess<TachiRuntime>(tachiRuntime);
      }
    }

    return SourceSuccess<SourceRuntimeHost>(
      SourceRuntimeHost._(
        () async {
          await tachiScope?.close();
          await browser?.dispose();
          if (ownsClient) client.close();
        },
        openTachi,
        platform: SourceRuntimePlatform.desktop,
        config: config,
        aidoku: aidoku,
        paperback: paperback,
        browserPort: browser,
        browserUnavailable: browserUnavailable,
        redactor: config.redactor,
      ),
    );
  }

  static Future<SourceOutcome<SourceRuntimeHost>> _startAndroid(
    SourceRuntimeHostConfig config,
    Directory storageRoot,
    http.Client client,
    bool ownsClient,
    TachiFetch tachiFetch,
    void Function(String) log,
  ) async {
    final gate = BackgroundGate();
    final SourceOutcome<AndroidAppForeground> fg = AndroidAppForeground.start();
    final AndroidAppForeground? foreground = fg.valueOrNull;
    if (foreground != null) {
      foreground.addListener(gate.setBackgrounded);
      gate.setBackgrounded(foreground.isBackgrounded);
    }

    final browser = InAppWebViewBrowserPort(
      config: InAppWebViewBrowserConfig(
        allowInteraction: config.allowInteraction,
        navigatorKey: config.navigatorKey,
        onLog: log,
      ),
    );
    if (foreground != null) {
      foreground.addListener(browser.setBackgrounded);
      browser.setBackgrounded(foreground.isBackgrounded);
    } else {
      browser.bindToAppLifecycle();
    }

    final SourceOutcome<AndroidAidokuBackend> aidokuBackend = AndroidAidokuBackend.register(
      AidokuSourceProvider(),
    );
    final SourceOutcome<SourceProvider> aidoku = switch (aidokuBackend) {
      SourceSuccess<AndroidAidokuBackend>(:final AndroidAidokuBackend value) => SourceSuccess<SourceProvider>(
        gate.provider(value.provider),
      ),
      SourceFailed<AndroidAidokuBackend>(:final SourceFailure failure) => SourceFailed<SourceProvider>(failure),
    };

    final PaperbackRuntimeLimits limits = config.paperbackLimits ?? await PaperbackRuntimeLimits.forCurrentDevice();
    final paperback = SourceSuccess<SourceProvider>(
      gate.provider(
        PaperbackSourceProvider(
          client: client,
          cache: ArtifactCache(Directory(p.join(storageRoot.path, 'paperback_artifacts'))),
          trust: _trustOf(config),
          browserPort: browser,
          interactionTimeout: config.interactionTimeout,
          limits: limits,
          onLog: log,
        ),
      ),
    );

    final tachiBackend = AndroidTachiBackend(
      arguments: <String>[
        if (config.allowInteraction) '--interactive-challenges=${config.interactionTimeout.inMilliseconds}',
      ],
    );
    ConversionRuntimeScope? tachiScope;
    SourceOutcome<TachiRuntime> openTachi() {
      final ConversionRuntimeScope scope = tachiBackend.scope(
        onLog: log,
        redactor: config.redactor,
        gate: gate,
      );
      tachiScope = scope;
      return SourceSuccess<TachiRuntime>(
        TachiRuntime.cached(
          worker: scope.worker,
          cache: ArtifactCache(Directory(p.join(storageRoot.path, 'tachi_artifacts'))),
          fetch: tachiFetch,
          policy: config.tachiPolicy,
        ),
      );
    }

    return SourceSuccess<SourceRuntimeHost>(
      SourceRuntimeHost._(
        () async {
          await tachiScope?.close();
          await browser.dispose();
          foreground?.dispose();
          if (ownsClient) client.close();
        },
        openTachi,
        platform: SourceRuntimePlatform.android,
        config: config,
        aidoku: aidoku,
        paperback: paperback,
        browserPort: browser,
        browserUnavailable: null,
        redactor: config.redactor,
      ),
    );
  }

  static Future<SourceOutcome<SourceRuntimeHost>> _startIos(
    SourceRuntimeHostConfig config,
    Directory storageRoot,
    http.Client client,
    bool ownsClient,
    TachiFetch tachiFetch,
    void Function(String) log,
  ) async {
    final browser = InAppWebViewBrowserPort(
      config: InAppWebViewBrowserConfig(
        allowInteraction: config.allowInteraction,
        navigatorKey: config.navigatorKey,
        onLog: log,
      ),
    )..bindToAppLifecycle();

    final SourceOutcome<IosAidokuBackend> aidokuBackend = IosAidokuBackend.register(AidokuSourceProvider());
    final SourceOutcome<SourceProvider> aidoku = switch (aidokuBackend) {
      SourceSuccess<IosAidokuBackend>(:final IosAidokuBackend value) => SourceSuccess<SourceProvider>(value.provider),
      SourceFailed<IosAidokuBackend>(:final SourceFailure failure) => SourceFailed<SourceProvider>(failure),
    };

    final PaperbackRuntimeLimits limits = config.paperbackLimits ?? await PaperbackRuntimeLimits.forCurrentDevice();
    final paperback = SourceSuccess<SourceProvider>(
      PaperbackSourceProvider(
        client: client,
        cache: ArtifactCache(Directory(p.join(storageRoot.path, 'paperback_artifacts'))),
        trust: _trustOf(config),
        browserPort: browser,
        interactionTimeout: config.interactionTimeout,
        limits: limits,
        onLog: log,
      ),
    );

    SourceOutcome<IosJvmRuntime> jvm;
    try {
      final bundle = BundledRuntime.prepare();
      final temp = Directory(p.join(storageRoot.path, 'jvm-tmp'))..createSync(recursive: true);
      jvm = SourceSuccess<IosJvmRuntime>(
        await IosJvmRuntime.start(
          javaHome: bundle.javaHome,
          options: bundle.productionOptions(tempDirectory: temp.path),
        ),
      );
    } on Object catch (e) {
      jvm = SourceFailed<IosJvmRuntime>(
        RuntimeUnavailableFailure(config.redactor.redact('The embedded JVM did not start: $e')),
      );
    }

    ConversionRuntimeScope? tachiScope;
    SourceOutcome<TachiRuntime> openTachi() {
      switch (jvm) {
        case SourceFailed<IosJvmRuntime>(:final SourceFailure failure):
          return SourceFailed<TachiRuntime>(failure);
        case SourceSuccess<IosJvmRuntime>(:final IosJvmRuntime value):
          final backend = IosTachiBackend(
            runtime: value,
            config: IosTachiConfig(
              limits: config.iosTachiSupervisorLimits,
              stateRoot: Directory(p.join(storageRoot.path, 'tachi_state'))..createSync(recursive: true),
            ),
          );
          final ConversionRuntimeScope scope = backend.scope(
            onLog: log,
            redactor: config.redactor,
            browserPort: browser,
          );
          tachiScope = scope;
          return SourceSuccess<TachiRuntime>(
            TachiRuntime.cached(
              worker: scope.worker,
              cache: ArtifactCache(Directory(p.join(storageRoot.path, 'tachi_artifacts'))),
              fetch: tachiFetch,
              policy: config.tachiPolicy,
            ),
          );
      }
    }

    return SourceSuccess<SourceRuntimeHost>(
      SourceRuntimeHost._(
        () async {
          await tachiScope?.close();
          await browser.dispose();
          if (ownsClient) client.close();
        },
        openTachi,
        platform: SourceRuntimePlatform.ios,
        config: config,
        aidoku: aidoku,
        paperback: paperback,
        browserPort: browser,
        browserUnavailable: null,
        redactor: config.redactor,
      ),
    );
  }

  /// Disposes all runtimes, browser ports, and lifecycle observers.
  Future<void> close() => _onClose();
}
