import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:manga_backup_core/manga_backup_core.dart';
import 'package:riverpod/riverpod.dart';

/// Health snapshot returned by `GET /api/v1/health` on `mangabackuputil serve`.
final class ServerHealth {
  const ServerHealth({
    required this.ok,
    required this.aidokuAvailable,
    required this.paperbackAvailable,
    required this.tachiAvailable,
    required this.browserAvailable,
    this.interactiveChallenges = false,
    this.vncUrl,
    this.tachiUnavailableReason,
    this.browserUnavailableReason,
  });

  factory ServerHealth.fromJson(Map<String, Object?> json) {
    final Map<String, Object?> runtimes =
        json['runtimes'] as Map<String, Object?>? ?? const <String, Object?>{};
    return ServerHealth(
      ok: json['ok'] == true,
      aidokuAvailable: runtimes['aidoku'] == true,
      paperbackAvailable: runtimes['paperback'] == true,
      tachiAvailable: runtimes['tachi'] == true,
      browserAvailable: json['browser'] == true,
      interactiveChallenges: json['interactiveChallenges'] == true,
      vncUrl: json['vncUrl'] as String?,
      tachiUnavailableReason: runtimes['tachiUnavailableReason'] as String?,
      browserUnavailableReason: json['browserUnavailableReason'] as String?,
    );
  }

  final bool ok;
  final bool aidokuAvailable;
  final bool paperbackAvailable;
  final bool tachiAvailable;
  final bool browserAvailable;
  final bool interactiveChallenges;
  final String? vncUrl;
  final String? tachiUnavailableReason;
  final String? browserUnavailableReason;
}

/// Pending Cloudflare / browser verification challenge reported by the server.
final class ServerPendingChallenge {
  const ServerPendingChallenge({
    required this.id,
    required this.sourceId,
    this.url,
    this.userAgent,
    this.vncUrl,
  });

  factory ServerPendingChallenge.fromJson(Map<String, Object?> json) =>
      ServerPendingChallenge(
        id: json['id']! as String,
        sourceId: json['sourceId']! as String,
        url: json['url'] as String?,
        userAgent: json['userAgent'] as String?,
        vncUrl: json['vncUrl'] as String?,
      );

  final String id;
  final String sourceId;
  final String? url;
  final String? userAgent;

  /// Optional live noVNC URL exposing the container's Xvfb WebKitGTK window.
  final String? vncUrl;
}

/// Snapshot of one server-side conversion job (`GET /api/v1/conversions/:id`).
final class ServerConversionJob {
  const ServerConversionJob({
    required this.jobId,
    required this.status,
    required this.current,
    required this.total,
    required this.message,
    this.pendingChallenges = const <ServerPendingChallenge>[],
    this.outputName,
    this.partialAccepted = false,
    this.report,
    this.error,
  });

  factory ServerConversionJob.fromJson(Map<String, Object?> json) {
    final Map<String, Object?> progress =
        json['progress'] as Map<String, Object?>? ?? const <String, Object?>{};
    final Object? rawChallenges = json['pendingChallenges'];
    final challenges = <ServerPendingChallenge>[
      if (rawChallenges is List<Object?>)
        for (final Object? item in rawChallenges)
          if (item is Map<String, Object?>)
            ServerPendingChallenge.fromJson(item),
    ];
    return ServerConversionJob(
      jobId: json['jobId']! as String,
      status: json['status']! as String,
      current: (progress['current'] as num?)?.toInt() ?? 0,
      total: (progress['total'] as num?)?.toInt() ?? 0,
      message: progress['message'] as String? ?? '',
      pendingChallenges: challenges,
      outputName: json['outputName'] as String?,
      partialAccepted: json['partialAccepted'] == true,
      report: json['report'] as Map<String, Object?>?,
      error: json['error'] as String?,
    );
  }

  final String jobId;
  final String status;
  final int current;
  final int total;
  final String message;
  final List<ServerPendingChallenge> pendingChallenges;
  final String? outputName;
  final bool partialAccepted;
  final Map<String, Object?>? report;
  final String? error;

  bool get isDone => status == 'completed' || status == 'failed';
}

/// HTTP client talking to `mangabackuputil serve` (e.g. inside the Docker
/// container). Pure Dart (`package:http`), so Flutter Web can run full Aidoku,
/// Paperback, Tachi, and WebView conversions with no browser CORS restrictions.
final class WebConversionClient {
  WebConversionClient({String baseUrl = '', http.Client? client})
    : baseUrl = baseUrl.endsWith('/')
          ? baseUrl.substring(0, baseUrl.length - 1)
          : baseUrl,
      _client = client ?? http.Client();

  /// Base URL of the server, or `''` for same-origin requests when the Flutter
  /// Web app is served directly by `mangabackuputil serve --web-dir`.
  final String baseUrl;
  final http.Client _client;

  Uri _uri(String path) => Uri.parse('$baseUrl$path');

  Future<ServerHealth> checkHealth() async {
    final http.Response res = await _client.get(_uri('/api/v1/health'));
    if (res.statusCode != 200) {
      throw StateError('Health check failed (${res.statusCode}): ${res.body}');
    }
    return ServerHealth.fromJson(jsonDecode(res.body) as Map<String, Object?>);
  }

  Future<String> startConversion({
    required Uint8List input,
    required BackupFormat sourceFormat,
    required BackupFormat targetFormat,
    String? inputName,
    List<String> repoUrls = const <String>[],
    Set<String> extensions = const <String>{},
    Set<String> sources = const <String>{},
    bool forceMigration = false,
    bool acceptPartial = false,
    Map<String, String> trustPins = const <String, String>{},
  }) async {
    final http.Response res = await _client.post(
      _uri('/api/v1/conversions'),
      headers: const <String, String>{'content-type': 'application/json'},
      body: jsonEncode(<String, Object?>{
        'inputBase64': base64Encode(input),
        if (inputName != null) 'inputName': inputName,
        'sourceFormat': sourceFormat.alias,
        'targetFormat': targetFormat.alias,
        if (repoUrls.isNotEmpty) 'repoUrls': repoUrls,
        if (extensions.isNotEmpty) 'extensions': extensions.toList(),
        if (sources.isNotEmpty) 'sources': sources.toList(),
        if (forceMigration) 'forceMigration': true,
        if (acceptPartial) 'acceptPartial': true,
        if (trustPins.isNotEmpty) 'trustPins': trustPins,
      }),
    );
    if (res.statusCode != 202) {
      throw StateError(
        'Failed to start conversion (${res.statusCode}): ${res.body}',
      );
    }
    final body = jsonDecode(res.body) as Map<String, Object?>;
    return body['jobId']! as String;
  }

  Future<ServerConversionJob> getJob(String jobId) async {
    final http.Response res = await _client.get(
      _uri('/api/v1/conversions/$jobId'),
    );
    if (res.statusCode != 200) {
      throw StateError('Failed to read job ($jobId): ${res.statusCode}');
    }
    return ServerConversionJob.fromJson(
      jsonDecode(res.body) as Map<String, Object?>,
    );
  }

  Future<Uint8List> downloadOutput(String jobId) async {
    final http.Response res = await _client.get(
      _uri('/api/v1/conversions/$jobId/output'),
    );
    if (res.statusCode != 200) {
      throw StateError('Failed to download output ($jobId): ${res.statusCode}');
    }
    return res.bodyBytes;
  }

  /// WebSocket URL for live progress & Cloudflare challenge events on [jobId].
  Uri jobWebSocketUri(String jobId) {
    final Uri httpUri = _uri('/api/v1/conversions/$jobId/ws');
    if (httpUri.scheme == 'https') return httpUri.replace(scheme: 'wss');
    if (httpUri.scheme == 'http') return httpUri.replace(scheme: 'ws');
    return httpUri;
  }

  /// Submits solved Cloudflare cookies and User-Agent (or cancels) a pending
  /// challenge on [jobId].
  Future<void> resolveChallenge({
    required String jobId,
    required String challengeId,
    List<Map<String, Object?>> cookies = const <Map<String, Object?>>[],
    String? userAgent,
    bool cancel = false,
  }) async {
    final http.Response res = await _client.post(
      _uri('/api/v1/conversions/$jobId/challenges/$challengeId'),
      headers: const <String, String>{'content-type': 'application/json'},
      body: jsonEncode(<String, Object?>{
        if (cancel) 'action': 'cancel',
        if (userAgent != null) 'userAgent': userAgent,
        if (cookies.isNotEmpty) 'cookies': cookies,
      }),
    );
    if (res.statusCode != 200) {
      throw StateError(
        'Failed to resolve challenge ($challengeId): ${res.statusCode} ${res.body}',
      );
    }
  }

  Future<void> deleteJob(String jobId) async {
    await _client.delete(_uri('/api/v1/conversions/$jobId'));
  }

  void close() => _client.close();
}

/// Default [WebConversionClient] pointing at `--dart-define=MBC_SERVER_URL`
/// (empty = same-origin, matching the Docker container layout).
final webConversionClientProvider = Provider<WebConversionClient>((Ref ref) {
  // ignore: do_not_use_environment
  const serverUrl = String.fromEnvironment('MBC_SERVER_URL');
  final client = WebConversionClient(
    baseUrl: serverUrl.isEmpty ? '' : serverUrl,
  );
  ref.onDispose(client.close);
  return client;
});
