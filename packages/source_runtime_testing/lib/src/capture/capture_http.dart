import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:source_runtime_testing/src/capture/capture_format.dart';

/// Loads committed captures from `<root>/<ecosystem>/<source>/`.
///
/// Bodies deduplicated across ecosystems live under `<root>/_shared_bodies/`
/// (or `<ecosystem>/_shared_bodies/` in staged mobile payloads).
CaptureSet loadCaptureSet(Directory captureDir) {
  final manifestFile = File(p.join(captureDir.path, captureManifestFileName));
  final manifest = CaptureManifest.fromJson(
    jsonDecode(manifestFile.readAsStringSync()) as Map<String, Object?>,
  );
  final bodies = <String, Uint8List>{
    for (final CaptureExchange e in manifest.exchanges)
      e.bodyFile: _resolveCaptureBody(captureDir, e.bodyFile).readAsBytesSync(),
  };
  return CaptureSet.fromParts(manifest, bodies);
}

File _resolveCaptureBody(Directory captureDir, String bodyFile) {
  final local = File(p.join(captureDir.path, bodyFile));
  if (local.existsSync()) return local;
  final String name = p.basename(bodyFile);
  final sharedRoot = File(p.join(captureDir.parent.parent.path, '_shared_bodies', name));
  if (sharedRoot.existsSync()) return sharedRoot;
  final sharedSibling = File(p.join(captureDir.parent.path, '_shared_bodies', name));
  if (sharedSibling.existsSync()) return sharedSibling;
  final sharedGrandparent = File(p.join(captureDir.parent.parent.parent.path, '_shared_bodies', name));
  if (sharedGrandparent.existsSync()) return sharedGrandparent;
  return local;
}

/// Locates `fixtures/source_captures/<ecosystem>/<source>` by walking up from
/// [start] (default: the current directory). Returns `null` if not found.
Directory? findCaptureDir(String ecosystem, String source, {Directory? start}) {
  Directory dir = start ?? Directory.current;
  while (true) {
    final candidate = Directory(p.join(dir.path, 'fixtures', 'source_captures', ecosystem, source));
    if (candidate.existsSync()) return candidate;
    final Directory parent = dir.parent;
    if (parent.path == dir.path) return null;
    dir = parent;
  }
}

/// HTTP client that serves only committed captures (replay mode).
///
/// A request without a capture throws [CaptureMissException] and is recorded
/// in [misses]. Hosts that swallow transport errors would otherwise hide the
/// miss, so tests must also assert [misses] is empty.
class ReplayHttpClient extends http.BaseClient {
  ReplayHttpClient(this.captures);

  final CaptureSet captures;

  /// Requests that had no committed capture, in order.
  final List<CaptureKey> misses = <CaptureKey>[];

  /// Requests served from captures, in order.
  final List<CaptureKey> served = <CaptureKey>[];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final Uint8List body = await request.finalize().toBytes();
    final CaptureKey key = captures.manifest.keyFor(request.method, request.url, body);
    final CapturedResponse response;
    try {
      response = captures.lookup(key);
    } on CaptureMissException {
      misses.add(key);
      rethrow;
    }
    served.add(key);
    return http.StreamedResponse(
      Stream<List<int>>.value(response.body),
      response.status,
      contentLength: response.body.length,
      request: request,
      headers: response.headers,
    );
  }
}

/// HTTP client that replays committed captures from multiple directories.
class MultiReplayHttpClient extends http.BaseClient {
  MultiReplayHttpClient(this.sets);

  factory MultiReplayHttpClient.load(Iterable<Directory> dirs) =>
      MultiReplayHttpClient(<CaptureSet>[for (final Directory d in dirs) loadCaptureSet(d)]);

  final List<CaptureSet> sets;
  final List<CaptureKey> misses = <CaptureKey>[];
  final List<CaptureKey> served = <CaptureKey>[];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final Uint8List body = await request.finalize().toBytes();
    CaptureKey? lastKey;
    for (final CaptureSet set in sets) {
      final CaptureKey key = set.manifest.keyFor(request.method, request.url, body);
      lastKey = key;
      try {
        final CapturedResponse response = set.lookup(key);
        served.add(key);
        return http.StreamedResponse(
          Stream<List<int>>.value(response.body),
          response.status,
          contentLength: response.body.length,
          request: request,
          headers: response.headers,
        );
      } on CaptureMissException {
        continue;
      }
    }
    final CaptureKey miss = lastKey ?? CaptureKey(method: request.method.toUpperCase(), url: request.url);
    misses.add(miss);
    throw CaptureMissException(miss);
  }
}
