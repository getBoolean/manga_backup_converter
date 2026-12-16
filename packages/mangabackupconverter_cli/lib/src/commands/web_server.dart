import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:desktop_webview/desktop_webview.dart' show DesktopBrowserPort;
import 'package:manga_backup_core/manga_backup_core.dart';
import 'package:mangabackupconverter_cli/src/commands/conversion_composition.dart';
import 'package:mangabackupconverter_cli/src/commands/convert_command.dart' show autoAcceptMatches;
import 'package:mangabackupconverter_cli/src/commands/desktop_runtime.dart';
import 'package:mangabackupconverter_cli/src/commands/file_stores.dart';
import 'package:mangabackupconverter_cli/src/commands/plugin_cache.dart';
import 'package:mangabackupconverter_cli/src/commands/server_challenge_browser_port.dart';
import 'package:mangabackupconverter_cli/src/pipeline/plugin_source_tachi.dart';
import 'package:path/path.dart' as p;
import 'package:relic/relic.dart';
import 'package:source_runtime/source_runtime.dart';
import 'package:tachi_plugin_loader/tachi_plugin_loader.dart';
import 'package:uuid/uuid.dart';
import 'package:web_socket/web_socket.dart' show CloseReceived, TextDataReceived, WebSocketEvent;

String _identityParam(String v) => v;
const _jobIdParam = PathParam<String>(#jobId, _identityParam);
const _challengeIdParam = PathParam<String>(#challengeId, _identityParam);

/// Configuration for [ConversionWebServer].
final class WebServerConfig {
  const WebServerConfig({
    this.host = '127.0.0.1',
    this.port = 8080,
    this.webDirectory,
    this.corsOrigin,
    this.vncUrl,
    this.tachiRuntimeManifest,
    this.webviewHelperManifest,
    this.dataDirectory,
    this.maxUploadBytes = 64 * 1024 * 1024,
    this.onLog,
  });

  final String host;
  final int port;

  /// Optional built Flutter Web directory to serve alongside `/api/v1/*`.
  final Directory? webDirectory;

  /// Value for `Access-Control-Allow-Origin`, or `null` for same-origin only.
  final String? corsOrigin;

  /// Optional live noVNC URL exposing the container's Xvfb WebKitGTK window
  /// for interactive Cloudflare challenge solving.
  final String? vncUrl;

  /// Explicit path to `tachi-runtime.json`, if overriding discovery.
  final String? tachiRuntimeManifest;

  /// Explicit path to `runtime-artifacts.json`, if overriding discovery.
  final String? webviewHelperManifest;

  /// Persistent cache/config directory (defaults to [userConfigDirectory]).
  final Directory? dataDirectory;

  /// Maximum HTTP request body size for `/api/v1/conversions`.
  final int maxUploadBytes;

  final void Function(String line)? onLog;
}

/// Self-hosted Relic HTTP + WebSocket server (and optional static Flutter Web
/// host) exposing the full desktop source-runner stack (Aidoku, Paperback,
/// Tachi, WebView) and interactive Cloudflare challenge completion to browser
/// clients.
final class ConversionWebServer {
  ConversionWebServer._({
    required this.config,
    required this._server,
    required this._formats,
    required this._dataRoot,
    required this._developmentRoot,
    required this._browser,
    required this._browserUnavailable,
    required this.address,
  });

  final WebServerConfig config;
  final RelicServer _server;
  final FormatRegistry _formats;
  final Directory _dataRoot;
  final Directory? _developmentRoot;
  final DesktopBrowserPort? _browser;
  final String? _browserUnavailable;
  final String address;
  final Map<String, _ServerJob> _jobs = <String, _ServerJob>{};
  final Uuid _uuid = const Uuid();

  /// Actual bound port (useful when [WebServerConfig.port] is `0`).
  int get port => _server.port;

  /// Starts listening on [WebServerConfig.host]:[WebServerConfig.port].
  static Future<ConversionWebServer> start(WebServerConfig config) async {
    final Directory dataRoot = config.dataDirectory ?? Directory(userConfigDirectory())
      ..createSync(recursive: true);
    final Directory? devRoot = developmentRepositoryRoot();
    final (DesktopBrowserPort? browser, String? browserUnavailable) = createCliBrowserPort(
      interactive: config.vncUrl != null,
      dataRoot: Directory(p.join(dataRoot.path, 'cache', 'webview')),
      manifest: locateWebViewHelperManifest(
        explicit: config.webviewHelperManifest,
        developmentRoot: devRoot,
      ),
      onLog: config.onLog,
    );

    final bindAddress = InternetAddress(config.host);
    late final ConversionWebServer instance;
    final RelicApp app = _buildApp(() => instance, config);
    final RelicServer relicServer = await app.serve(
      address: bindAddress,
      port: config.port,
    );
    return instance = ConversionWebServer._(
      config: config,
      server: relicServer,
      formats: cliFormatRegistry(),
      dataRoot: dataRoot,
      developmentRoot: devRoot,
      browser: browser,
      browserUnavailable: browserUnavailable,
      address: bindAddress.address,
    );
  }

  static RelicApp _buildApp(
    ConversionWebServer Function() getServer,
    WebServerConfig config,
  ) {
    final app = RelicApp();
    if (config.corsOrigin != null && config.corsOrigin!.isNotEmpty) {
      app.use('/', _corsMiddleware(config.corsOrigin!));
    }

    app
      ..get('/api/v1/health', (Request req) => getServer()._handleHealth(req))
      ..post(
        '/api/v1/conversions',
        (Request req) => getServer()._handleStartConversion(req),
      )
      ..get(
        '/api/v1/conversions/:jobId',
        (Request req) => getServer()._handleGetJob(req),
      )
      ..delete(
        '/api/v1/conversions/:jobId',
        (Request req) => getServer()._handleDeleteJob(req),
      )
      ..get(
        '/api/v1/conversions/:jobId/output',
        (Request req) => getServer()._handleDownloadOutput(req),
      )
      ..post(
        '/api/v1/conversions/:jobId/challenges/:challengeId',
        (Request req) => getServer()._handleResolveChallenge(req),
      )
      ..get(
        '/api/v1/conversions/:jobId/ws',
        (Request req) => getServer()._handleJobWebSocket(req),
      );

    final Directory? webDir = config.webDirectory;
    if (webDir != null) {
      final indexFile = File(p.join(webDir.path, 'index.html'));
      final Handler staticHandler = StaticHandler.directory(
        webDir,
        cacheControl: (_, _) => CacheControlHeader(noCache: true),
        defaultHandler: (Request req) {
          if (req.url.path.startsWith('/api/')) {
            return _jsonResponse(404, <String, Object?>{
              'error': 'Unknown API endpoint',
            });
          }
          if (!indexFile.existsSync()) {
            return Response.notFound();
          }
          return Response.ok(
            body: Body.fromString(
              indexFile.readAsStringSync(),
              mimeType: MimeType.html,
            ),
          );
        },
      ).asHandler;
      app.fallback = staticHandler;
    } else {
      app.fallback = (Request req) => _jsonResponse(404, <String, Object?>{
        'error': 'Not found',
      });
    }
    return app;
  }

  static Middleware _corsMiddleware(String origin) => (Handler next) {
    final corsHeaders = <String, List<String>>{
      'access-control-allow-origin': <String>[origin],
      'access-control-allow-methods': <String>['GET, POST, DELETE, OPTIONS'],
      'access-control-allow-headers': <String>['content-type, authorization'],
    };
    return (Request req) async {
      if (req.method == Method.options) {
        return Response.noContent(headers: Headers.fromMap(corsHeaders));
      }
      final Result result = await next(req);
      if (result is Response) {
        final merged = <String, List<String>>{};
        result.headers.forEach((HeaderName k, String v) {
          merged.putIfAbsent(k.lower, () => <String>[]).add(v);
        });
        merged.addAll(corsHeaders);
        return result.copyWith(headers: Headers.fromMap(merged));
      }
      return result;
    };
  };

  /// Stops accepting requests, cancels pending challenges, and disposes the
  /// desktop browser helper.
  Future<void> close() async {
    for (final _ServerJob job in _jobs.values) {
      job.close('Server shutting down');
    }
    _jobs.clear();
    await _server.close(force: true);
    await _browser?.dispose();
  }

  Response _handleHealth(Request req) {
    final DesktopTachiRuntime tachi = _newTachiRuntime(Redactor(), null);
    final SourceFailure? tachiErr = probeTachiWorker(tachi);
    return _jsonResponse(200, <String, Object?>{
      'ok': true,
      'runtimes': <String, Object?>{
        'aidoku': true,
        'paperback': true,
        'tachi': tachiErr == null,
        if (tachiErr != null) 'tachiUnavailableReason': tachiErr.message,
      },
      'browser': _browser != null,
      'interactiveChallenges': _browser != null,
      if (config.vncUrl != null) 'vncUrl': config.vncUrl,
      if (_browserUnavailable != null) 'browserUnavailableReason': _browserUnavailable,
      'formats': <String, Object?>{
        'inputs': <String>[
          for (final BackupFormat f in BackupFormat.values)
            if (_formats.codecFor(f) != null) f.alias,
        ],
        'outputs': <String>[
          for (final BackupFormat f in _formats.outputFormats) f.alias,
        ],
      },
    });
  }

  Future<Response> _handleStartConversion(Request req) async {
    final String rawBody;
    try {
      rawBody = await req.readAsString(maxLength: config.maxUploadBytes);
    } on MaxBodySizeExceeded {
      return _jsonResponse(413, <String, Object?>{
        'error': 'Payload exceeds ${config.maxUploadBytes} bytes limit',
      });
    }

    final Object? decoded;
    try {
      decoded = jsonDecode(rawBody);
    } on FormatException catch (e) {
      return _jsonResponse(400, <String, Object?>{
        'error': 'Invalid JSON body: ${e.message}',
      });
    }
    if (decoded is! Map<String, Object?>) {
      return _jsonResponse(400, <String, Object?>{
        'error': 'Expected a JSON object body',
      });
    }

    final Object? rawB64 = decoded['inputBase64'];
    final Object? rawSource = decoded['sourceFormat'];
    final Object? rawTarget = decoded['targetFormat'];
    if (rawB64 is! String || rawSource is! String || rawTarget is! String) {
      return _jsonResponse(400, <String, Object?>{
        'error': 'Required fields: inputBase64 (string), sourceFormat (string), targetFormat (string)',
      });
    }

    final Uint8List inputBytes;
    try {
      inputBytes = base64Decode(rawB64);
    } on FormatException catch (e) {
      return _jsonResponse(400, <String, Object?>{
        'error': 'Invalid base64 in inputBase64: ${e.message}',
      });
    }

    final BackupFormat? sourceFormat = _findFormat(rawSource);
    final BackupFormat? targetFormat = _findFormat(rawTarget);
    if (sourceFormat == null || targetFormat == null) {
      return _jsonResponse(400, <String, Object?>{
        'error': 'Unsupported format(s): sourceFormat="$rawSource", targetFormat="$rawTarget"',
      });
    }

    final String inputName = (decoded['inputName'] as String?) ?? 'backup';
    final List<String> repoUrls = _stringList(decoded['repoUrls']);
    final Set<String> extensionIds = _stringList(decoded['extensions']).toSet();
    final Set<String> sourceIds = _stringList(decoded['sources']).toSet();
    final forceMigration = decoded['forceMigration'] == true;
    final acceptPartial = decoded['acceptPartial'] == true;
    final Map<Uri, String> trustPins = _parseTrustPins(decoded['trustPins']);

    final String jobId = _uuid.v4();
    final String baseName = p.basenameWithoutExtension(inputName);
    final outputName = '${baseName}_converted${targetFormat.extensions.first}';
    final job = _ServerJob(id: jobId, outputName: outputName);
    _jobs[jobId] = job;

    unawaited(
      _runJob(
        job: job,
        request: ConversionRequest(
          input: inputBytes,
          inputName: inputName,
          sourceFormat: sourceFormat,
          targetFormat: targetFormat,
          repoUrls: repoUrls,
          sources: sourceIds,
          forceMigration: forceMigration,
        ),
        extensionIds: extensionIds,
        sourceIds: sourceIds,
        acceptPartial: acceptPartial,
        trustPins: trustPins,
      ),
    );

    return _jsonResponse(202, <String, Object?>{
      'jobId': jobId,
      'status': job.status,
    });
  }

  Response _handleGetJob(Request req) {
    final String? jobId = req.pathParameters[_jobIdParam];
    final _ServerJob? job = jobId == null ? null : _jobs[jobId];
    if (job == null) {
      return _jsonResponse(404, <String, Object?>{
        'error': 'Unknown conversion job "$jobId"',
      });
    }
    return _jsonResponse(200, job.toJson());
  }

  Response _handleDeleteJob(Request req) {
    final String? jobId = req.pathParameters[_jobIdParam];
    final _ServerJob? job = jobId == null ? null : _jobs.remove(jobId);
    if (job == null) {
      return _jsonResponse(404, <String, Object?>{
        'error': 'Unknown conversion job "$jobId"',
      });
    }
    job.close('Deleted by client');
    return _jsonResponse(200, <String, Object?>{'deleted': true});
  }

  Response _handleDownloadOutput(Request req) {
    final String? jobId = req.pathParameters[_jobIdParam];
    final _ServerJob? job = jobId == null ? null : _jobs[jobId];
    if (job == null) {
      return _jsonResponse(404, <String, Object?>{
        'error': 'Unknown conversion job "$jobId"',
      });
    }
    final Uint8List? bytes = job.outputBytes;
    if (bytes == null) {
      return _jsonResponse(409, <String, Object?>{
        'error': 'Job "${job.id}" has no output yet (status: ${job.status})',
      });
    }
    return Response.ok(
      body: Body.fromData(bytes, mimeType: MimeType.octetStream),
      headers: Headers.fromMap(<String, List<String>>{
        'content-disposition': <String>[
          'attachment; filename="${job.outputName}"',
        ],
      }),
    );
  }

  Future<Response> _handleResolveChallenge(Request req) async {
    final String? jobId = req.pathParameters[_jobIdParam];
    final String? challengeId = req.pathParameters[_challengeIdParam];
    final _ServerJob? job = jobId == null ? null : _jobs[jobId];
    if (job == null || challengeId == null) {
      return _jsonResponse(404, <String, Object?>{
        'error': 'Unknown conversion job "$jobId"',
      });
    }
    final ServerChallengeBrowserPort? bridge = job.challengePort;
    if (bridge == null) {
      return _jsonResponse(409, <String, Object?>{
        'error': 'Job "$jobId" has no active browser challenge bridge',
      });
    }

    final Object? decoded;
    try {
      final String raw = await req.readAsString(maxLength: 256 * 1024);
      decoded = raw.trim().isEmpty ? <String, Object?>{} : jsonDecode(raw);
    } on Object catch (e) {
      return _jsonResponse(400, <String, Object?>{
        'error': 'Invalid challenge payload: $e',
      });
    }
    if (decoded is! Map<String, Object?>) {
      return _jsonResponse(400, <String, Object?>{
        'error': 'Expected a JSON object body',
      });
    }

    final ChallengeResolution resolution = _parseChallengeResolution(decoded);
    final bool resolved = await bridge.resolveChallenge(
      challengeId,
      resolution,
    );
    if (!resolved) {
      return _jsonResponse(404, <String, Object?>{
        'error': 'Unknown or already-resolved challenge "$challengeId"',
      });
    }
    return _jsonResponse(200, <String, Object?>{'resolved': true});
  }

  Result _handleJobWebSocket(Request req) {
    final String? jobId = req.pathParameters[_jobIdParam];
    final _ServerJob? job = jobId == null ? null : _jobs[jobId];
    if (job == null) {
      return _jsonResponse(404, <String, Object?>{
        'error': 'Unknown conversion job "$jobId"',
      });
    }
    return WebSocketUpgrade((RelicWebSocket ws) async {
      ws.sendText(
        jsonEncode(<String, Object?>{
          'type': 'snapshot',
          'job': job.toJson(),
        }),
      );
      final StreamSubscription<String> sub = job.events.listen(ws.sendText);
      try {
        await for (final WebSocketEvent event in ws.events) {
          if (event is TextDataReceived) {
            await _handleWsCommand(job, event.text);
          } else if (event is CloseReceived) {
            break;
          }
        }
      } finally {
        await sub.cancel();
      }
    });
  }

  Future<void> _handleWsCommand(_ServerJob job, String raw) async {
    try {
      final Object? decoded = jsonDecode(raw);
      if (decoded is! Map<String, Object?>) return;
      if (decoded['type'] == 'resolve_challenge') {
        final Object? cid = decoded['challengeId'];
        if (cid is String && job.challengePort != null) {
          await job.challengePort!.resolveChallenge(
            cid,
            _parseChallengeResolution(decoded),
          );
        }
      }
    } on FormatException {
      // Ignore malformed client messages.
    }
  }

  Future<void> _runJob({
    required _ServerJob job,
    required ConversionRequest request,
    required Set<String> extensionIds,
    required Set<String> sourceIds,
    required bool acceptPartial,
    required Map<Uri, String> trustPins,
  }) async {
    final redactor = Redactor();
    final ServerChallengeBrowserPort? challengePort = _browser == null
        ? null
        : ServerChallengeBrowserPort(
            inner: _browser,
            vncUrl: config.vncUrl,
            onChallengeOpened: job.addChallenge,
            onChallengeClosed: job.removeChallenge,
          );
    job.challengePort = challengePort;

    final DesktopTachiRuntime tachi = _newTachiRuntime(redactor, challengePort);
    final RuntimeRegistry runtimes = cliRuntimeRegistry(
      cache: PluginCache(
        cacheDir: Directory(p.join(_dataRoot.path, 'cache', 'plugins')),
      ),
      tachi: tachi,
      cacheRoot: _dataRoot.path,
      interactionTimeout: CliBrowserPolicy.interactionTimeout,
      onSettings: (SettingsSnapshot s) => s.allSecretValues.forEach(redactor.addSecret),
      onLog: (String line) => config.onLog?.call(redactor.redact(line)),
      browserPort: challengePort,
      redactor: redactor,
    );

    final TrustStore baseTrust = FileTrustStore(
      p.join(_dataRoot.path, 'trust.json'),
    );
    final TrustStore trustStore = trustPins.isEmpty ? baseTrust : PinnedTrustStore(baseTrust, trustPins);

    final conversionJob = ConversionJob(
      formats: _formats,
      runtimes: runtimes,
      trustStore: trustStore,
      redact: redactor.redact,
      onOwnerOpened: tachi.attach,
    );

    final output = _MemoryConversionOutput();
    final selection = CallbackSelectionPort(
      onSelectSources: (SourceSelectionRequest req) async {
        final ExtensionResolution resolution = resolveExtensions(
          req,
          extensionIds: extensionIds,
          sourceIds: sourceIds,
          canAskUser: false,
        );
        return switch (resolution) {
          Picked(:final List<ExtensionEntry> extensions) => extensions,
          NeedsUser() => throw StateError(
            'Specify "extensions" or "sources" to run plugin migration via the web API',
          ),
          Fail(:final ExtensionResolutionFailure reason) => throw StateError(
            'Extension selection failed: ${reason.name}',
          ),
        };
      },
      onConfirmMatches: autoAcceptMatches,
      acceptPartial: acceptPartial,
    );

    try {
      final ConversionResult result = await conversionJob.run(
        request,
        output,
        ConversionSession(
          selection: selection,
          onProgress: job.updateProgress,
        ),
      );
      job
        ..outputBytes = output.bytes
        ..reportJson = result.report.toJson()
        ..partialAccepted = result.partialAccepted
        ..markCompleted();
    } on Object catch (e) {
      job.markFailed(redactor.redact('$e'));
    } finally {
      challengePort?.cancelAll('Conversion finished');
    }
  }

  DesktopTachiRuntime _newTachiRuntime(
    Redactor redactor,
    BrowserPort? browserPort,
  ) => DesktopTachiRuntime(
    browserPort: browserPort,
    interactionTimeout: CliBrowserPolicy.interactionTimeout,
    interactiveChallenges: browserPort != null,
    locate: () => TachiWorkerLocation.resolve(
      manifestPath: config.tachiRuntimeManifest ?? packagedTachiManifest(),
      developmentRoot: _developmentRoot,
    ),
    cacheDirectory: Directory(p.join(_dataRoot.path, 'cache', 'tachi')),
    fetch: httpTachiFetch,
    onLog: (String line) => config.onLog?.call(redactor.redact(line)),
    redactor: redactor,
  );

  static Response _jsonResponse(int statusCode, Map<String, Object?> body) => Response(
    statusCode,
    body: Body.fromString(jsonEncode(body), mimeType: MimeType.json),
  );

  static ChallengeResolution _parseChallengeResolution(
    Map<String, Object?> decoded,
  ) {
    final bool cancelled = decoded['action'] == 'cancel' || decoded['cancelled'] == true;
    final userAgent = decoded['userAgent'] as String?;
    final cookies = <BrowserCookie>[];
    final Object? rawCookies = decoded['cookies'];
    if (rawCookies is List<Object?>) {
      for (final Object? item in rawCookies) {
        if (item is Map<String, Object?>) {
          final Object? name = item['name'];
          final Object? value = item['value'];
          if (name is String && value is String) {
            cookies.add(
              BrowserCookie(
                name: name,
                value: value,
                domain: item['domain'] as String?,
                path: item['path'] as String?,
                secure: item['secure'] == true,
                httpOnly: item['httpOnly'] == true,
              ),
            );
          }
        }
      }
    }
    return ChallengeResolution(
      cookies: cookies,
      userAgent: userAgent,
      cancelled: cancelled,
    );
  }

  static BackupFormat? _findFormat(String alias) {
    final String lower = alias.toLowerCase();
    for (final BackupFormat f in BackupFormat.values) {
      if (f.alias.toLowerCase() == lower) return f;
    }
    return null;
  }

  static List<String> _stringList(Object? raw) => raw is List<Object?>
      ? <String>[
          for (final Object? v in raw)
            if (v is String) v,
        ]
      : const <String>[];

  static Map<Uri, String> _parseTrustPins(Object? raw) {
    if (raw is! Map<String, Object?>) return const <Uri, String>{};
    final pins = <Uri, String>{};
    for (final MapEntry<String, Object?> entry in raw.entries) {
      final Uri? uri = Uri.tryParse(entry.key);
      if (uri != null && entry.value is String) {
        pins[uri] = entry.value! as String;
      }
    }
    return pins;
  }
}

final class _ServerJob {
  _ServerJob({required this.id, required this.outputName});

  final String id;
  final String outputName;
  final StreamController<String> _events = StreamController<String>.broadcast();
  final Map<String, PendingBrowserChallenge> _challenges = <String, PendingBrowserChallenge>{};

  ServerChallengeBrowserPort? challengePort;
  String status = 'running';
  int current = 0;
  int total = 0;
  String message = 'Starting...';
  Uint8List? outputBytes;
  Map<String, Object?>? reportJson;
  bool partialAccepted = false;
  String? error;

  Stream<String> get events => _events.stream;

  void _emit(Map<String, Object?> event) {
    if (!_events.isClosed) _events.add(jsonEncode(event));
  }

  void updateProgress(int c, int t, String m) {
    current = c;
    total = t;
    message = m;
    _emit(<String, Object?>{
      'type': 'progress',
      'current': c,
      'total': t,
      'message': m,
    });
  }

  void addChallenge(PendingBrowserChallenge challenge) {
    _challenges[challenge.id] = challenge;
    _emit(<String, Object?>{
      'type': 'challenge',
      'challenge': challenge.toJson(),
    });
  }

  void removeChallenge(String challengeId) {
    if (_challenges.remove(challengeId) != null) {
      _emit(<String, Object?>{
        'type': 'challenge_resolved',
        'challengeId': challengeId,
      });
    }
  }

  void markCompleted() {
    status = 'completed';
    _emit(<String, Object?>{'type': 'completed', 'job': toJson()});
  }

  void markFailed(String err) {
    error = err;
    status = 'failed';
    _emit(<String, Object?>{'type': 'failed', 'error': err});
  }

  void close(String reason) {
    challengePort?.cancelAll(reason);
    if (!_events.isClosed) unawaited(_events.close());
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'jobId': id,
    'status': status,
    'progress': <String, Object?>{
      'current': current,
      'total': total,
      'message': message,
    },
    'pendingChallenges': <Map<String, Object?>>[
      for (final PendingBrowserChallenge c in _challenges.values) c.toJson(),
    ],
    if (status == 'completed') 'outputName': outputName,
    if (status == 'completed') 'partialAccepted': partialAccepted,
    if (reportJson != null) 'report': reportJson,
    if (error != null) 'error': error,
  };
}

final class _MemoryConversionOutput implements ConversionOutput {
  Uint8List? bytes;

  @override
  Future<void> publish(Uint8List data) async {
    bytes = Uint8List.fromList(data);
  }
}
