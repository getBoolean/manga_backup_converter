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
import 'package:mangabackupconverter_cli/src/pipeline/plugin_source_tachi.dart';
import 'package:path/path.dart' as p;
import 'package:source_runtime/source_runtime.dart';
import 'package:tachi_plugin_loader/tachi_plugin_loader.dart';
import 'package:uuid/uuid.dart';

/// Configuration for [ConversionWebServer].
final class WebServerConfig {
  const WebServerConfig({
    this.host = '127.0.0.1',
    this.port = 8080,
    this.webDirectory,
    this.corsOrigin,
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

/// Self-hosted HTTP API (and optional static Flutter Web host) exposing the
/// full desktop source-runner stack (Aidoku, Paperback, Tachi, WebView) to
/// web clients without browser CORS limitations.
final class ConversionWebServer {
  ConversionWebServer._({
    required this.config,
    required this._server,
    required this._formats,
    required this._dataRoot,
    required this._developmentRoot,
    required this._browser,
    required this._browserUnavailable,
  });

  final WebServerConfig config;
  final HttpServer _server;
  final FormatRegistry _formats;
  final Directory _dataRoot;
  final Directory? _developmentRoot;
  final DesktopBrowserPort? _browser;
  final String? _browserUnavailable;
  final Map<String, _ServerJob> _jobs = <String, _ServerJob>{};
  final Uuid _uuid = const Uuid();

  /// Actual bound port (useful when [WebServerConfig.port] is `0`).
  int get port => _server.port;

  /// Actual bound host address.
  String get address => _server.address.address;

  /// Starts listening on [WebServerConfig.host]:[WebServerConfig.port].
  static Future<ConversionWebServer> start(WebServerConfig config) async {
    final Directory dataRoot = config.dataDirectory ?? Directory(userConfigDirectory())
      ..createSync(recursive: true);
    final Directory? devRoot = developmentRepositoryRoot();
    final (DesktopBrowserPort? browser, String? browserUnavailable) = createCliBrowserPort(
      interactive: false,
      dataRoot: Directory(p.join(dataRoot.path, 'cache', 'webview')),
      manifest: locateWebViewHelperManifest(
        explicit: config.webviewHelperManifest,
        developmentRoot: devRoot,
      ),
      onLog: config.onLog,
    );
    final HttpServer httpServer = await HttpServer.bind(
      config.host,
      config.port,
    );
    final instance = ConversionWebServer._(
      config: config,
      server: httpServer,
      formats: cliFormatRegistry(),
      dataRoot: dataRoot,
      developmentRoot: devRoot,
      browser: browser,
      browserUnavailable: browserUnavailable,
    );
    unawaited(instance._serveLoop());
    return instance;
  }

  /// Stops accepting requests and disposes the desktop browser helper.
  Future<void> close() async {
    await _server.close(force: true);
    await _browser?.dispose();
    _jobs.clear();
  }

  Future<void> _serveLoop() async {
    await for (final HttpRequest request in _server) {
      unawaited(_handleRequest(request));
    }
  }

  void _applyCors(HttpResponse response) {
    final String? origin = config.corsOrigin;
    if (origin == null || origin.isEmpty) return;
    response.headers
      ..set('access-control-allow-origin', origin)
      ..set('access-control-allow-methods', 'GET, POST, DELETE, OPTIONS')
      ..set('access-control-allow-headers', 'content-type, authorization');
  }

  Future<void> _sendJson(
    HttpResponse response,
    int statusCode,
    Map<String, Object?> body,
  ) async {
    response.statusCode = statusCode;
    response.headers.contentType = ContentType.json;
    response.write(jsonEncode(body));
    await response.close();
  }

  Future<void> _handleRequest(HttpRequest request) async {
    final HttpResponse response = request.response;
    _applyCors(response);
    if (request.method == 'OPTIONS') {
      response.statusCode = HttpStatus.noContent;
      await response.close();
      return;
    }

    final List<String> segments = request.uri.pathSegments;
    try {
      if (segments.length >= 2 && segments[0] == 'api' && segments[1] == 'v1') {
        await _handleApi(request, segments.sublist(2));
        return;
      }
      if (config.webDirectory != null) {
        await _serveStatic(request, config.webDirectory!);
        return;
      }
      await _sendJson(response, HttpStatus.notFound, <String, Object?>{
        'error': 'Not found',
      });
    } on Object catch (e) {
      config.onLog?.call('[serve] request error: $e');
      try {
        await _sendJson(
          response,
          HttpStatus.internalServerError,
          <String, Object?>{'error': '$e'},
        );
      } on Object {
        // Response already closed.
      }
    }
  }

  Future<void> _handleApi(HttpRequest request, List<String> rest) async {
    final HttpResponse response = request.response;
    if (rest.length == 1 && rest[0] == 'health' && request.method == 'GET') {
      final DesktopTachiRuntime tachi = _newTachiRuntime(Redactor());
      final SourceFailure? tachiErr = probeTachiWorker(tachi);
      await _sendJson(response, HttpStatus.ok, <String, Object?>{
        'ok': true,
        'runtimes': <String, Object?>{
          'aidoku': true,
          'paperback': true,
          'tachi': tachiErr == null,
          if (tachiErr != null) 'tachiUnavailableReason': tachiErr.message,
        },
        'browser': _browser != null,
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
      return;
    }

    if (rest.length == 1 && rest[0] == 'conversions' && request.method == 'POST') {
      await _startConversion(request);
      return;
    }

    if (rest.length == 2 && rest[0] == 'conversions') {
      final String jobId = rest[1];
      final _ServerJob? job = _jobs[jobId];
      if (job == null) {
        await _sendJson(response, HttpStatus.notFound, <String, Object?>{
          'error': 'Unknown conversion job "$jobId"',
        });
        return;
      }
      if (request.method == 'GET') {
        await _sendJson(response, HttpStatus.ok, job.toJson());
        return;
      }
      if (request.method == 'DELETE') {
        _jobs.remove(jobId);
        await _sendJson(response, HttpStatus.ok, <String, Object?>{
          'deleted': true,
        });
        return;
      }
    }

    if (rest.length == 3 && rest[0] == 'conversions' && rest[2] == 'output' && request.method == 'GET') {
      final _ServerJob? job = _jobs[rest[1]];
      if (job == null) {
        await _sendJson(response, HttpStatus.notFound, <String, Object?>{
          'error': 'Unknown conversion job "${rest[1]}"',
        });
        return;
      }
      final Uint8List? bytes = job.outputBytes;
      if (bytes == null) {
        await _sendJson(response, HttpStatus.conflict, <String, Object?>{
          'error': 'Job "${job.id}" has no output yet (status: ${job.status})',
        });
        return;
      }
      response.statusCode = HttpStatus.ok;
      response.headers.contentType = ContentType.binary;
      response.headers.set(
        'content-disposition',
        'attachment; filename="${job.outputName}"',
      );
      response.add(bytes);
      await response.close();
      return;
    }

    await _sendJson(response, HttpStatus.notFound, <String, Object?>{
      'error': 'Unknown API endpoint',
    });
  }

  Future<void> _startConversion(HttpRequest request) async {
    final HttpResponse response = request.response;
    final builder = BytesBuilder(copy: false);
    var totalBytes = 0;
    await for (final List<int> chunk in request) {
      totalBytes += chunk.length;
      if (totalBytes > config.maxUploadBytes) {
        await _sendJson(
          response,
          HttpStatus.requestEntityTooLarge,
          <String, Object?>{
            'error': 'Payload exceeds ${config.maxUploadBytes} bytes limit',
          },
        );
        return;
      }
      builder.add(chunk);
    }

    final Object? decoded;
    try {
      decoded = jsonDecode(utf8.decode(builder.takeBytes()));
    } on FormatException catch (e) {
      await _sendJson(response, HttpStatus.badRequest, <String, Object?>{
        'error': 'Invalid JSON body: ${e.message}',
      });
      return;
    }
    if (decoded is! Map<String, Object?>) {
      await _sendJson(response, HttpStatus.badRequest, <String, Object?>{
        'error': 'Expected a JSON object body',
      });
      return;
    }

    final Object? rawB64 = decoded['inputBase64'];
    final Object? rawSource = decoded['sourceFormat'];
    final Object? rawTarget = decoded['targetFormat'];
    if (rawB64 is! String || rawSource is! String || rawTarget is! String) {
      await _sendJson(response, HttpStatus.badRequest, <String, Object?>{
        'error': 'Required fields: inputBase64 (string), sourceFormat (string), targetFormat (string)',
      });
      return;
    }

    final Uint8List inputBytes;
    try {
      inputBytes = base64Decode(rawB64);
    } on FormatException catch (e) {
      await _sendJson(response, HttpStatus.badRequest, <String, Object?>{
        'error': 'Invalid base64 in inputBase64: ${e.message}',
      });
      return;
    }

    final BackupFormat? sourceFormat = _findFormat(rawSource);
    final BackupFormat? targetFormat = _findFormat(rawTarget);
    if (sourceFormat == null || targetFormat == null) {
      await _sendJson(response, HttpStatus.badRequest, <String, Object?>{
        'error': 'Unsupported format(s): sourceFormat="$rawSource", targetFormat="$rawTarget"',
      });
      return;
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

    await _sendJson(response, HttpStatus.accepted, <String, Object?>{
      'jobId': jobId,
      'status': job.status,
    });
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
    final DesktopTachiRuntime tachi = _newTachiRuntime(redactor);
    final RuntimeRegistry runtimes = cliRuntimeRegistry(
      cache: PluginCache(
        cacheDir: Directory(p.join(_dataRoot.path, 'cache', 'plugins')),
      ),
      tachi: tachi,
      cacheRoot: _dataRoot.path,
      interactionTimeout: CliBrowserPolicy.interactionTimeout,
      onSettings: (SettingsSnapshot s) => s.allSecretValues.forEach(redactor.addSecret),
      onLog: (String line) => config.onLog?.call(redactor.redact(line)),
      browserPort: _browser,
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
          onProgress: (int current, int total, String message) {
            job.current = current;
            job.total = total;
            job.message = message;
          },
        ),
      );
      job.outputBytes = output.bytes;
      job.reportJson = result.report.toJson();
      job.partialAccepted = result.partialAccepted;
      job.status = 'completed';
    } on Object catch (e) {
      job.error = redactor.redact('$e');
      job.status = 'failed';
    }
  }

  DesktopTachiRuntime _newTachiRuntime(Redactor redactor) => DesktopTachiRuntime(
    browserPort: _browser,
    interactionTimeout: CliBrowserPolicy.interactionTimeout,
    locate: () => TachiWorkerLocation.resolve(
      manifestPath: config.tachiRuntimeManifest ?? packagedTachiManifest(),
      developmentRoot: _developmentRoot,
    ),
    cacheDirectory: Directory(p.join(_dataRoot.path, 'cache', 'tachi')),
    fetch: httpTachiFetch,
    onLog: (String line) => config.onLog?.call(redactor.redact(line)),
    redactor: redactor,
  );

  Future<void> _serveStatic(HttpRequest request, Directory webDir) async {
    final HttpResponse response = request.response;
    if (request.method != 'GET' && request.method != 'HEAD') {
      response.statusCode = HttpStatus.methodNotAllowed;
      await response.close();
      return;
    }
    final String root = p.canonicalize(webDir.path);
    final String rel = request.uri.path == '/' ? 'index.html' : request.uri.path.replaceFirst(RegExp('^/+'), '');
    final String candidate = p.canonicalize(p.join(root, rel));
    if (!p.isWithin(root, candidate) && candidate != root) {
      response.statusCode = HttpStatus.forbidden;
      await response.close();
      return;
    }
    var file = File(candidate);
    if (!file.existsSync()) {
      // SPA fallback for Flutter client-side routes.
      file = File(p.join(root, 'index.html'));
      if (!file.existsSync()) {
        response.statusCode = HttpStatus.notFound;
        await response.close();
        return;
      }
    }
    response.statusCode = HttpStatus.ok;
    response.headers.set('content-type', _mimeType(file.path));
    if (request.method == 'GET') {
      await response.addStream(file.openRead());
    }
    await response.close();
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

  static String _mimeType(String filePath) => switch (p.extension(filePath)) {
    '.html' => 'text/html; charset=utf-8',
    '.js' || '.mjs' => 'application/javascript; charset=utf-8',
    '.css' => 'text/css; charset=utf-8',
    '.json' => 'application/json; charset=utf-8',
    '.wasm' => 'application/wasm',
    '.png' => 'image/png',
    '.jpg' || '.jpeg' => 'image/jpeg',
    '.svg' => 'image/svg+xml',
    '.ico' => 'image/x-icon',
    '.woff2' => 'font/woff2',
    '.ttf' => 'font/ttf',
    _ => 'application/octet-stream',
  };
}

final class _ServerJob {
  _ServerJob({required this.id, required this.outputName});

  final String id;
  final String outputName;
  String status = 'running';
  int current = 0;
  int total = 0;
  String message = 'Starting...';
  Uint8List? outputBytes;
  Map<String, Object?>? reportJson;
  bool partialAccepted = false;
  String? error;

  Map<String, Object?> toJson() => <String, Object?>{
    'jobId': id,
    'status': status,
    'progress': <String, Object?>{
      'current': current,
      'total': total,
      'message': message,
    },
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
