// Desktop branch of the composition root (Windows, macOS, Linux).
//
// - Aidoku: the shared `AidokuSourceProvider` (WASM worker isolate).
// - Paperback: `PaperbackPluginLoader` (QuickJS-ng worker isolate with device
//   limits from `PaperbackRuntimeLimits.forCurrentDevice()`); `executeInWebView`
//   and 0.8 Cloudflare bypass run through `DesktopBrowserPort`.
// - Tachi: the shared JVM worker (`tools/tachi-source-runner`, length-prefixed
//   Protobuf RPC) owned per conversion by `ConversionRuntimeScope`, sharing the
//   same `DesktopBrowserPort` for `android.webkit` and Cloudflare challenges.
// - Browser: `DesktopBrowserPort` (`packages/desktop_webview`, WebView2 on
//   Windows, WKWebView on macOS, WebKitGTK + automatic `xvfb-run` on Linux).

part of 'conversion_composition.dart';

/// Environment variable naming a development checkout explicitly for locating
/// desktop build outputs (`tachi-source-runner` and `desktop_webview_helper`).
const String desktopDevelopmentRootVariable = 'MANGA_BACKUP_CONVERTER_DEV_ROOT';

/// What the desktop Flutter runtimes run with (Windows, macOS, Linux).
final class DesktopConversionConfig extends LocalRuntimeConfig {
  DesktopConversionConfig({
    required super.storageRoot,
    required super.interactionTimeout,
    this.interactive = true,
    super.client,
    super.aidokuSiteClient,
    super.paperbackSiteClient,
    super.tachiFetch,
    super.tachiPolicy,
    this.tachiManifestPath,
    this.tachiHandshakeDeadline,
    this.tachiReplay = const <String>[],
    this.webviewHelperManifest,
    this.developmentRoot,
    this.browserStartupTimeout = const Duration(seconds: 60),
    this.browserShutdownGrace = const Duration(seconds: 10),
    this.browserWipeRetry = const Duration(seconds: 120),
    this.browserOffline = false,
    super.paperbackLimits,
    super.onLog,
    super.redactor,
  });

  /// Whether visible browser windows may open for Cloudflare challenges and
  /// `executeInWebView` interactions. `false` for unattended runs.
  final bool interactive;

  /// Explicit path to `tachi-runtime.json`; when `null`, checks packaged
  /// `runtime/tachi/tachi-runtime.json` beside the executable and then
  /// [developmentRoot].
  final String? tachiManifestPath;

  /// Optional override for the JVM worker handshake deadline.
  final Duration? tachiHandshakeDeadline;

  /// Test only: capture directories the JVM worker replays (fail-closed).
  final List<String> tachiReplay;

  /// Explicit path to the WebView helper's `runtime-artifacts.json`.
  final File? webviewHelperManifest;

  /// Explicit repository checkout root for development builds. Never guessed
  /// from parent folders in release builds.
  final Directory? developmentRoot;

  final Duration browserStartupTimeout;
  final Duration browserShutdownGrace;
  final Duration browserWipeRetry;
  final bool browserOffline;
}

/// The host's local source runtimes on desktop (Windows, macOS, Linux),
/// created once per app process ([start]).
final class DesktopSourceRuntimes extends LocalSourceRuntimes {
  DesktopSourceRuntimes._({
    required DesktopConversionConfig super.config,
    required DesktopBrowserPort? browserPort,
    required super.browserUnavailable,
    required super.paperbackLimits,
  }) : _desktopBrowser = browserPort,
       super._(
         aidoku: SourceSuccess<SourceProvider>(
           AidokuSourceProvider(httpClient: config.aidokuSiteClient),
         ),
         browserPort: browserPort,
       );

  /// Starts the long-lived desktop parts: resolves the desktop WebView helper
  /// (if installed) and probes Paperback device limits. Nothing heavy starts
  /// until a conversion loads a package.
  static Future<SourceOutcome<DesktopSourceRuntimes>> start(
    DesktopConversionConfig config,
  ) async {
    if (!Platform.isWindows && !Platform.isMacOS && !Platform.isLinux) {
      return const SourceFailed<DesktopSourceRuntimes>(
        RuntimeUnavailableFailure(
          'The desktop source runtimes run on Windows, macOS, and Linux only',
        ),
      );
    }
    final Directory? devRoot = _resolveDevRoot(config.developmentRoot);
    final (DesktopBrowserPort? browser, SourceFailure? browserErr) =
        _createBrowserPort(config, devRoot);
    if (browserErr != null) {
      config.onLog?.call(
        config.redactor.redact('[desktop_webview] ${browserErr.message}'),
      );
    }
    final PaperbackRuntimeLimits limits =
        config.paperbackLimits ??
        await PaperbackRuntimeLimits.forCurrentDevice();
    config.onLog?.call('[paperback] limits $limits');
    return SourceSuccess<DesktopSourceRuntimes>(
      DesktopSourceRuntimes._(
        config: config,
        browserPort: browser,
        browserUnavailable: browserErr,
        paperbackLimits: limits,
      ),
    );
  }

  final DesktopBrowserPort? _desktopBrowser;

  DesktopConversionConfig get _config => config as DesktopConversionConfig;

  /// The current conversion's Tachi worker scope, once a Tachi package loaded.
  ConversionRuntimeScope? get tachiScope => _tachiScope;
  ConversionRuntimeScope? _tachiScope;

  SourceOutcome<TachiWorkerLocation> _locateTachi() {
    final Directory? devRoot = _resolveDevRoot(_config.developmentRoot);
    final String? manifestPath =
        _config.tachiManifestPath ?? _packagedTachiManifest();
    return TachiWorkerLocation.resolve(
      manifestPath: manifestPath,
      handshakeDeadline: _config.tachiHandshakeDeadline,
      developmentRoot: devRoot,
    );
  }

  @override
  SourceFailure? _tachiProbe() => _locateTachi().failureOrNull;

  @override
  SourceOutcome<TachiRuntime> _openTachi(_ConversionScope scope) {
    switch (_locateTachi()) {
      case SourceFailed<TachiWorkerLocation>(:final SourceFailure failure):
        return SourceFailed<TachiRuntime>(failure);
      case SourceSuccess<TachiWorkerLocation>(
        value: final TachiWorkerLocation location,
      ):
        late final TachiRuntime tachiRuntime;
        final stateDir = Directory(
          p.join(config.storageRoot.path, 'tachi_state'),
        )..createSync(recursive: true);
        final workers = ConversionRuntimeScope(
          workerSpec: location.spec(
            stateDirectory: stateDir.path,
            replay: _config.tachiReplay,
            browser: browserPort != null,
            interactiveChallenges: _config.interactive && browserPort != null
                ? config.interactionTimeout
                : null,
          ),
          limits: AdoptWorkerLimits(
            handshakeDeadline: location.handshakeDeadline,
            interactionTimeout: config.interactionTimeout,
          ),
          onLog: _log,
          redactor: config.redactor,
          browserPort: browserPort,
          resolveBrowserSource: (String? packageId, String sourceId) =>
              tachiRuntime.browserIdentity(packageId, sourceId),
        );
        _tachiScope = workers;
        scope.closeTachi = () async {
          if (identical(_tachiScope, workers)) _tachiScope = null;
          await workers.close();
        };
        tachiRuntime = TachiRuntime.cached(
          worker: workers.worker,
          cache: ArtifactCache(
            Directory(p.join(config.storageRoot.path, 'tachi_artifacts')),
          ),
          fetch: config.tachiFetch,
          policy: config.tachiPolicy,
        );
        return SourceSuccess<TachiRuntime>(tachiRuntime);
    }
  }

  @override
  Future<void> close() async {
    await super.close();
    await _desktopBrowser?.dispose();
  }

  static Directory? _resolveDevRoot(Directory? explicit) {
    if (explicit != null) return explicit;
    final String? envRoot =
        Platform.environment[desktopDevelopmentRootVariable];
    if (envRoot != null && envRoot.isNotEmpty) {
      return Directory(p.normalize(p.absolute(envRoot)));
    }
    return null;
  }

  static Directory? _packagedRuntimeDirectory() {
    final String exeDir = p.dirname(Platform.resolvedExecutable);
    for (final candidate in <String>[
      p.join(exeDir, 'runtime'),
      p.join(exeDir, '..', 'runtime'),
      p.join(exeDir, '..', 'Resources', 'runtime'),
    ]) {
      final dir = Directory(p.normalize(candidate));
      if (File(p.join(dir.path, 'runtime-manifest.json')).existsSync()) {
        return dir;
      }
    }
    return null;
  }

  static String? _packagedTachiManifest() {
    final Directory? runtime = _packagedRuntimeDirectory();
    if (runtime == null) return null;
    final String path = p.join(runtime.path, 'tachi', 'tachi-runtime.json');
    return File(path).existsSync() ? path : null;
  }

  static File? _locateWebViewManifest(
    File? explicit,
    Directory? developmentRoot,
  ) {
    if (explicit != null) return explicit;
    final Directory? runtime = _packagedRuntimeDirectory();
    if (runtime != null) {
      final packaged = File(
        p.join(
          runtime.path,
          'desktop_webview',
          RuntimeArtifactManifest.fileName,
        ),
      );
      if (packaged.existsSync()) return packaged;
    }
    if (developmentRoot == null) return null;
    final dev = File(
      p.join(
        developmentRoot.path,
        'packages',
        'desktop_webview',
        'build',
        'helper',
        RuntimeArtifactManifest.fileName,
      ),
    );
    return dev.existsSync() ? dev : null;
  }

  static (DesktopBrowserPort?, SourceFailure?) _createBrowserPort(
    DesktopConversionConfig config,
    Directory? devRoot,
  ) {
    final File? manifest = _locateWebViewManifest(
      config.webviewHelperManifest,
      devRoot,
    );
    if (manifest == null || !manifest.existsSync()) {
      return (
        null,
        const RuntimeUnavailableFailure(
          'Desktop WebView helper is not installed '
          '(no ${RuntimeArtifactManifest.fileName})',
        ),
      );
    }
    final File helper;
    try {
      final RuntimeArtifact? artifact = RuntimeArtifactManifest.load(
        manifest,
      ).findForHost(RuntimeArtifactManifest.webviewHelper);
      if (artifact == null) {
        return (
          null,
          RuntimeUnavailableFailure(
            '${manifest.path} lists no helper for '
            '${RuntimeArtifactManifest.hostOs}-${RuntimeArtifactManifest.hostArch}',
          ),
        );
      }
      helper = artifact.verifiedFile();
    } on RuntimeArtifactException catch (e) {
      return (null, RuntimeUnavailableFailure(e.message));
    } on FormatException catch (e) {
      return (
        null,
        RuntimeUnavailableFailure('Unreadable ${manifest.path}: ${e.message}'),
      );
    }
    final dataRoot = Directory(p.join(config.storageRoot.path, 'webview'));
    return (
      DesktopBrowserPort(
        DesktopWebViewConfig(
          helperExecutable: helper,
          dataRoot: dataRoot,
          startupTimeout: config.browserStartupTimeout,
          shutdownGrace: config.browserShutdownGrace,
          allowVisibleWindows: config.interactive,
          offline: config.browserOffline,
          onLog: config.onLog,
          wipeRetry: config.browserWipeRetry,
        ),
      ),
      null,
    );
  }
}
