import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// Test transport for an opt-in, single-origin live smoke. Every request, including
/// requests issued concurrently by the extension, shares the same budget.
class LiveSiteClient extends http.BaseClient {
  LiveSiteClient._(this._inner, this._origin, {this.wait = Future<void>.delayed});

  LiveSiteClient.withMock(
    MockClient transport,
    Uri origin, {
    Future<void> Function(Duration) wait = Future<void>.delayed,
  }) : this._(transport, origin.origin, wait: wait);

  final String _origin;

  File? _reservation;

  /// Reserve the run before opening a network client. A second process using
  /// the same user cache must wait an hour, even if the first run failed.
  static Future<LiveSiteClient> open(Uri origin, {Directory? cache, MockClient? transport}) async {
    if (transport == null && Platform.environment['MBC_LIVE_SOURCES'] != '1') {
      throw StateError('Live source tests require MBC_LIVE_SOURCES=1');
    }
    if (origin.scheme != 'https') throw ArgumentError.value(origin, 'origin', 'HTTPS required');
    final Directory directory =
        cache ??
        Directory(
          '${Platform.environment[Platform.isWindows ? 'LOCALAPPDATA' : 'HOME']!}/.mbc-live-smoke',
        );
    await directory.create(recursive: true);
    // Preserve the original reservation across upgrades and share it across all suites.
    final stamp = File('${directory.path}/weebcentral.resume-after');
    await _reserve(stamp, DateTime.now().toUtc().add(const Duration(hours: 1)));
    return LiveSiteClient._(transport ?? http.Client(), origin.origin).._reservation = stamp;
  }

  static Future<void> _reserve(File stamp, DateTime until, {bool extend = false}) async {
    final RandomAccessFile file = await stamp.open(mode: FileMode.append);
    try {
      await file.lock();
      final DateTime now = DateTime.now().toUtc();
      await file.setPosition(0);
      final String contents = utf8.decode(await file.read(await file.length()));
      final DateTime? previous = contents.isEmpty ? null : DateTime.parse(contents);
      if (extend && previous != null && previous.isAfter(until)) return;
      if (!extend && previous != null && previous.isAfter(now)) {
        throw StateError('The live smoke may resume after $previous');
      }
      await file.truncate(0);
      await file.setPosition(0);
      await file.writeString(until.toIso8601String());
      await file.flush();
    } finally {
      await file.close();
    }
  }

  final http.Client _inner;
  final Future<void> Function(Duration) wait;
  Future<void> _queue = Future<void>.value();
  bool _stopped = false;
  int _sent = 0;
  int get sent => _sent;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    final Future<http.StreamedResponse> result = _queue.then((_) => _send(request));
    _queue = result.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {
        close();
      },
    );
    return result;
  }

  Future<http.StreamedResponse> _send(http.BaseRequest request) async {
    if (_stopped || _sent >= 8) throw StateError('Live smoke stopped or request budget exhausted');
    if (request.url.origin != _origin) {
      throw StateError('Live smoke requested an unexpected origin');
    }
    if (_sent > 0) await wait(const Duration(seconds: 15));
    if (_stopped) throw StateError('Live smoke closed while waiting');
    request.followRedirects = false;
    _sent++;
    final http.StreamedResponse response = await _inner.send(request).timeout(const Duration(seconds: 30));
    if (response.statusCode >= 300 || response.headers.containsKey(HttpHeaders.retryAfterHeader)) {
      final String? retry = response.headers[HttpHeaders.retryAfterHeader];
      if (retry != null && _reservation != null) {
        final int? seconds = int.tryParse(retry.trim());
        final DateTime now = DateTime.now().toUtc();
        final DateTime resume = seconds == null ? HttpDate.parse(retry) : now.add(Duration(seconds: seconds));
        if (resume.isAfter(now)) {
          await _reserve(_reservation!, resume.toUtc(), extend: true);
        }
      }
      throw StateError('Live smoke stopped at HTTP ${response.statusCode}; no retry');
    }
    final Uint8List bytes = await response.stream.toBytes().timeout(const Duration(seconds: 30));
    return http.StreamedResponse(Stream.value(bytes), response.statusCode, headers: response.headers, request: request);
  }

  @override
  void close() {
    _stopped = true;
    _inner.close();
  }
}
