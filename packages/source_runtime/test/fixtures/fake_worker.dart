// A fake source worker for supervisor tests. Compiled to a native executable
// by the tests and launched as a real subprocess.
//
// Speaks worker protocol v1 (`proto/worker_rpc.proto`, 4-byte big-endian
// length-prefixed binary Protobuf frames) for all real protocol operations;
// test-only `echo`/`stats` directives carry UTF-8 JSON inside the RpcFrame
// payload/ok bytes.
//
// Arguments:
//   --bad-version          answer the handshake with protocol version 2
//   --startup-garbage      print a non-protocol line before anything else
//   --handshake-wait=PATH  delay the handshake reply until PATH exists
//   --fail-package=ID      fail package.load for ID
//   --ignore-shutdown      never answer or act on shutdown
//   --bad-handshake        answer the handshake without its capabilities
//   --malformed-load=ID    answer package.load for ID with a malformed reply
//   --limits=JSON          report this handshake `limits` object
//   --prepare-lie          artifact.prepare reports a digest that is not the output's
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:fixnum/fixnum.dart' show Int64;
import 'package:source_runtime/src/backends/proto/worker_rpc.pb.dart' as pb;

int _gen = 0;
final Map<String, Completer<void>> _cancels = <String, Completer<void>>{};
final Map<String, Completer<pb.RpcFrame>> _reverse = <String, Completer<pb.RpcFrame>>{};
final Map<String, pb.RpcFrame> _held = <String, pb.RpcFrame>{};
final Set<String> _issuedHandles = <String>{};
final Map<String, int> _activePerPackage = <String, int>{};
final Map<String, int> _maxPerPackage = <String, int>{};
final Map<String, String> _loaded = <String, String>{};
final Map<String, Map<String, Object?>> _settings = <String, Map<String, Object?>>{};
final List<Object?> _disposed = <Object?>[];
final List<Object?> _prepared = <Object?>[];
final List<Map<String, Object?>> _events = <Map<String, Object?>>[];
int _active = 0;
int _maxActive = 0;
int _handleCounter = 0;
int _reverseCounter = 0;

final List<String> _inFlightReverse = <String>[];
late List<String> _args;

Uint8List _frameBytes(pb.RpcFrame frame) {
  final Uint8List body = frame.writeToBuffer();
  final out = Uint8List(4 + body.length);
  ByteData.sublistView(out, 0, 4).setUint32(0, body.length);
  out.setRange(4, out.length, body);
  return out;
}

void _write(pb.RpcFrame frame) {
  stdout.add(_frameBytes(frame));
}

Uint8List _jsonBytes(Map<String, Object?> map) => Uint8List.fromList(utf8.encode(jsonEncode(map)));

pb.RpcFrame _res(
  String id, {
  Uint8List? ok,
  String? errCode,
  String? errMessage,
  String? errTrust,
  int? gen,
}) => pb.RpcFrame(
  version: 1,
  type: pb.FrameType.FRAME_TYPE_RES,
  id: id,
  gen: Int64(gen ?? _gen),
  ok: errCode == null ? (ok ?? Uint8List(0)) : null,
  err: errCode == null ? null : pb.RpcError(code: errCode, message: errMessage ?? errCode, trust: errTrust),
);

String? _arg(String name) {
  for (final String a in _args) {
    if (a.startsWith('--$name=')) return a.substring(name.length + 3);
  }
  return null;
}

Map<String, Object?> _settingsToMap(pb.SettingsPayload s) {
  Object? decodeVal(pb.SettingValue v) {
    if (v.hasStringVal()) return v.stringVal;
    if (v.hasBoolVal()) return v.boolVal;
    if (v.hasIntVal()) return v.intVal.toInt();
    if (v.hasStringList()) return v.stringList.values;
    return null;
  }

  return <String, Object?>{
    'values': <String, Object?>{
      for (final MapEntry<String, pb.SettingValue> e in s.values.entries) e.key: decodeVal(e.value),
    },
    'secrets': Map<String, String>.from(s.secrets),
    'revision': s.revision,
    if (s.sources.isNotEmpty)
      'sources': <String, Object?>{
        for (final MapEntry<String, pb.SourceSettingsScope> e in s.sources.entries)
          e.key: <String, Object?>{
            'values': <String, Object?>{
              for (final MapEntry<String, pb.SettingValue> v in e.value.values.entries) v.key: decodeVal(v.value),
            },
            'secrets': Map<String, String>.from(e.value.secrets),
          },
      },
  };
}

Future<void> main(List<String> args) async {
  _args = args;
  if (args.contains('--startup-garbage')) stdout.writeln('worker starting up');
  final buffer = BytesBuilder(copy: false);
  await for (final List<int> chunk in stdin) {
    if (chunk.isEmpty) continue;
    buffer.add(chunk);
    while (buffer.length >= 4) {
      final Uint8List data = buffer.takeBytes();
      final int len = ByteData.sublistView(data, 0, 4).getUint32(0);
      if (data.length < 4 + len) {
        buffer.add(data);
        break;
      }
      final body = Uint8List.sublistView(data, 4, 4 + len);
      if (data.length > 4 + len) {
        buffer.add(Uint8List.sublistView(data, 4 + len));
      }
      final frame = pb.RpcFrame.fromBuffer(body);
      unawaited(_dispatch(frame));
    }
  }
  exit(0);
}

bool _isJsonDirective(Uint8List payload) => payload.isNotEmpty && payload.first == 0x7B;

Future<void> _dispatch(pb.RpcFrame frame) async {
  final String id = frame.id;
  switch (frame.type) {
    case pb.FrameType.FRAME_TYPE_CANCEL:
      _cancels[id]?.complete();
      return;
    case pb.FrameType.FRAME_TYPE_RRES:
      _reverse.remove(id)?.complete(frame);
      return;
    case pb.FrameType.FRAME_TYPE_EVENT:
      _onEvent(frame);
      return;
    case pb.FrameType.FRAME_TYPE_REQ:
      break;
    default:
      return;
  }
  final String op = frame.op;
  final payload = Uint8List.fromList(frame.payload);
  final String? pkg = frame.hasPkg() ? frame.pkg : null;

  // Test-only JSON directive shortcut (used by background_gate_test on real ops
  // and by worker_supervisor_test on `echo`).
  if (_isJsonDirective(payload)) {
    final map = jsonDecode(utf8.decode(payload)) as Map<String, Object?>;
    if (op == 'echo' || map.containsKey('fake')) {
      await _runDirective(id, pkg, op, map);
      return;
    }
  }

  switch (op) {
    case 'handshake':
      _gen = frame.gen.toInt();
      final String? waitFile = _arg('handshake-wait');
      if (waitFile != null) {
        while (!File(waitFile).existsSync()) {
          await Future<void>.delayed(const Duration(milliseconds: 20));
        }
      }
      if (args.contains('--bad-version')) {
        _write(pb.RpcFrame(version: 2, type: pb.FrameType.FRAME_TYPE_RES, id: id, gen: Int64(_gen), ok: Uint8List(0)));
        return;
      }
      if (args.contains('--bad-handshake')) {
        _write(_res(id, ok: pb.HandshakeResponse(protocolVersion: 1, worker: 'fake').writeToBuffer()));
        return;
      }
      final String? limitsArg = _arg('limits');
      pb.WorkerReportedLimits? limitsProto;
      if (limitsArg != null) {
        final raw = jsonDecode(limitsArg) as Map<String, Object?>;
        limitsProto = pb.WorkerReportedLimits(
          poolSize: raw['poolSize'] as int?,
          operationDeadlineMs: raw['operationDeadlineMs'] == null ? null : Int64(raw['operationDeadlineMs']! as int),
          cancelGraceMs: raw['cancelGraceMs'] == null ? null : Int64(raw['cancelGraceMs']! as int),
          interactionTimeoutMs: raw['interactionTimeoutMs'] == null ? null : Int64(raw['interactionTimeoutMs']! as int),
          shutdownGraceMs: raw['shutdownGraceMs'] == null ? null : Int64(raw['shutdownGraceMs']! as int),
        );
      }
      _write(
        _res(
          id,
          ok: pb.HandshakeResponse(
            protocolVersion: 1,
            worker: 'fake',
            pid: Int64(pid),
            capabilities: pb.WorkerCapabilities(apiFamilies: <String>['fake-1'], browser: true),
            limits: limitsProto,
          ).writeToBuffer(),
        ),
      );
      return;
    case 'artifact.prepare':
      final req = pb.ArtifactPrepareRequest.fromBuffer(payload);
      _prepared.add(<String, Object?>{
        'pkg': pkg,
        'loaded': _loaded.containsKey(pkg),
        'trustedSigners': req.trustedSigners,
      });
      File(req.outputPath).writeAsBytesSync(File(req.inputPath).readAsBytesSync());
      final artifact = pb.ArtifactBinding(
        sha256: args.contains('--prepare-lie') ? '0' * 64 : req.artifact.sha256,
        kind: 'jar',
        version: req.artifact.version,
      );
      _write(
        _res(
          id,
          ok: pb.ArtifactPrepareResponse(
            artifact: artifact,
            producer: 'fake-prepare',
            converterVersion: 'fake.1',
          ).writeToBuffer(),
        ),
      );
      return;
    case 'shutdown':
      if (args.contains('--ignore-shutdown')) return;
      _write(_res(id));
      await stdout.flush();
      exit(0);
    case 'stats':
      _write(
        _res(
          id,
          ok: _jsonBytes(<String, Object?>{
            'pid': pid,
            'maxActive': _maxActive,
            'maxPerPackage': _maxPerPackage,
            'loaded': _loaded,
            'settings': _settings,
            'disposed': _disposed,
            'prepared': _prepared,
            'events': _events,
          }),
        ),
      );
      return;
    case 'package.load':
      final req = pb.PackageLoadRequest.fromBuffer(payload);
      final String pkgId = pkg!;
      if (_arg('fail-package') == pkgId) {
        _write(_res(id, errCode: 'artifact-incompatible', errMessage: 'fake load failure for $pkgId'));
        return;
      }
      _loaded[pkgId] = req.artifact.sha256;
      _settings[pkgId] = _settingsToMap(req.settings);
      if (_arg('malformed-load') == pkgId) {
        _write(_res(id, ok: Uint8List.fromList(<int>[0xFF, 0xFF, 0xFF])));
        return;
      }
      _write(
        _res(
          id,
          ok: pb.PackageLoadResponse(
            sources: <pb.LoadedSource>[
              pb.LoadedSource(
                sourceId: '9223372036854775807',
                name: 'Fake $pkgId',
                capabilities: pb.SourceCapabilities(operations: <String>['search', 'mangaDetails', 'chapterList']),
              ),
            ],
          ).writeToBuffer(),
        ),
      );
      return;
    case 'package.unload':
      final String pkgId = pkg!;
      _loaded.remove(pkgId);
      _settings.remove(pkgId);
      _write(_res(id));
      return;
    case 'settings.update':
      final req = pb.SettingsUpdateRequest.fromBuffer(payload);
      final String pkgId = pkg!;
      if (!_loaded.containsKey(pkgId)) {
        _write(_res(id, errCode: 'stale-reference', errMessage: 'package $pkgId is not loaded'));
        return;
      }
      if (req.settings.values['failUpdate']?.boolVal == true) {
        _write(_res(id, errCode: 'source-error', errMessage: 'fake settings update failure'));
        return;
      }
      _settings[pkgId] = _settingsToMap(req.settings);
      _write(_res(id));
      return;
    case 'dispose':
      final req = pb.DisposeRequest.fromBuffer(payload);
      _disposed.add(<String, Object?>{'pkg': pkg, 'handles': req.hasHandles ? req.handles : null});
      _write(_res(id));
      return;
    case 'search':
      _write(_searchReply(id, pb.SearchRequest.fromBuffer(payload)));
      return;
    case 'details':
      _write(_detailsReply(id, pb.DetailsRequest.fromBuffer(payload)));
      return;
    default:
      _write(_res(id, errCode: 'unsupported-api', errMessage: 'unknown op $op'));
      return;
  }
}

List<String> get args => _args;

Future<void> _runDirective(String id, String? pkg, String op, Map<String, Object?> payload) async {
  final Map<String, Object?> fake = (payload['fake'] as Map<String, Object?>?) ?? <String, Object?>{};
  final cancel = Completer<void>();
  _cancels[id] = cancel;
  final String key = pkg ?? '';
  _active++;
  _activePerPackage[key] = (_activePerPackage[key] ?? 0) + 1;
  if (_active > _maxActive) _maxActive = _active;
  if (_activePerPackage[key]! > (_maxPerPackage[key] ?? 0)) _maxPerPackage[key] = _activePerPackage[key]!;
  try {
    if (fake['stderr'] case final String text) {
      final List<int> bytes = utf8.encode('$text\n');
      if (fake['stderrSplit'] == true) {
        final int mid = bytes.length ~/ 2;
        stderr.add(bytes.sublist(0, mid));
        await stderr.flush();
        await Future<void>.delayed(const Duration(milliseconds: 10));
        stderr.add(bytes.sublist(mid));
        await stderr.flush();
      } else {
        stderr.add(bytes);
      }
    }
    if (fake['crash'] == true) exit(3);
    if (fake['crashOnce'] case final String marker) {
      if (!File(marker).existsSync()) {
        File(marker).writeAsStringSync('crashed');
        exit(3);
      }
    }
    if (fake['stdoutGarbage'] == true) {
      stdout.writeln('debug: this is not a frame');
      return;
    }
    if (fake['orphanReverse'] == true) {
      _write(
        pb.RpcFrame(
          version: 1,
          type: pb.FrameType.FRAME_TYPE_RREQ,
          id: 'r-orphan',
          gen: Int64(_gen),
          op: 'host.browser.evaluate',
          of: 'no-such-request',
          payload: Uint8List(0),
        ),
      );
      return;
    }
    if (fake['stdoutText'] case final String text) {
      stdout.writeln(text);
      return;
    }
    if (fake['errorTrust'] case final String reason) {
      _write(_res(id, errCode: 'artifact-incompatible', errMessage: 'untrusted signer', errTrust: reason));
      return;
    }
    if (fake['errorMessage'] case final String message) {
      _write(_res(id, errCode: 'source-error', errMessage: message));
      return;
    }
    if (fake['malformed'] == true) {
      final bad = Uint8List.fromList(<int>[0, 0, 0, 3, 0xFF, 0xFF, 0xFF]);
      stdout.add(bad);
      return;
    }
    if (fake['unknownReply'] == true) {
      _write(_res('no-such-request'));
      return;
    }
    if (fake['hang'] == true) {
      await Completer<void>().future;
    }
    if (fake['hangUntilCancel'] == true) {
      await cancel.future;
      _write(_res(id, errCode: 'cancelled', errMessage: 'cooperatively cancelled'));
      return;
    }
    if (fake['delayMs'] case final int ms) {
      await Future.any(<Future<void>>[Future<void>.delayed(Duration(milliseconds: ms)), cancel.future]);
      if (cancel.isCompleted) {
        _write(_res(id, errCode: 'cancelled', errMessage: 'cooperatively cancelled'));
        return;
      }
    }
    if (fake['batch'] case final String tag) {
      final pb.RpcFrame? otherReply = _held.remove(tag);
      final pb.RpcFrame mine = _res(id, ok: _jsonBytes(<String, Object?>{'echo': payload['value']}));
      if (otherReply == null) {
        _held[tag] = mine;
        return;
      }
      stdout.add(<int>[..._frameBytes(otherReply), ..._frameBytes(mine)]);
      return;
    }
    if (fake['reverse'] case final Map<String, Object?> reverse) {
      final rid = 'r${++_reverseCounter}';
      final done = Completer<pb.RpcFrame>();
      _reverse[rid] = done;
      _inFlightReverse.add(id);
      final Uint8List reqPayload = reverse['payloadB64'] is String
          ? base64Decode(reverse['payloadB64']! as String)
          : Uint8List(0);
      _write(
        pb.RpcFrame(
          version: 1,
          type: pb.FrameType.FRAME_TYPE_RREQ,
          id: rid,
          gen: Int64(_gen),
          op: reverse['op']! as String,
          of: id,
          payload: reqPayload,
        ),
      );
      final pb.RpcFrame reply = await done.future;
      _inFlightReverse.remove(id);
      _write(
        _res(
          id,
          ok: _jsonBytes(<String, Object?>{
            if (reply.hasOk()) 'reverseB64': base64Encode(reply.ok),
            if (reply.hasErr())
              'reverseError': <String, Object?>{
                'code': reply.err.code,
                'message': reply.err.message,
                if (reply.err.hasOperation()) 'operation': reply.err.operation,
                if (reply.err.hasTrust()) 'trust': reply.err.trust,
              },
            'eventsAtReply': <Object?>[for (final Map<String, Object?> e in _events) e['op']],
          }),
        ),
      );
      return;
    }
    pb.RpcFrame reply = _res(id, ok: _jsonBytes(<String, Object?>{'echo': payload['value']}));
    if (fake['wrongGen'] == true) {
      reply = _res(id, ok: _jsonBytes(<String, Object?>{'echo': payload['value']}), gen: _gen + 1);
    }
    if (fake['oversized'] case final int size) {
      reply = _res(id, ok: Uint8List(size));
    }
    if (fake['split'] == true) {
      final Uint8List bytes = _frameBytes(reply);
      for (var i = 0; i < bytes.length; i += 3) {
        stdout.add(bytes.sublist(i, i + 3 > bytes.length ? bytes.length : i + 3));
        await stdout.flush();
      }
      return;
    }
    _write(reply);
  } finally {
    _cancels.remove(id);
    _active--;
    _activePerPackage[key] = _activePerPackage[key]! - 1;
  }
}

pb.RpcFrame _searchReply(String id, pb.SearchRequest req) {
  final handle = 'h$pid-${++_handleCounter}';
  _issuedHandles.add(handle);
  return _res(
    id,
    ok: pb.SearchResponse(
      hits: <pb.SearchHit>[
        pb.SearchHit(
          ref: pb.NativeMangaRef(
            source: req.source,
            mangaId: 'manga-for-${req.query}',
            settingsRevision: req.settingsRevision,
            contextJson: jsonEncode(<String, Object?>{'url': '/manga/${req.query}'}),
          ),
          title: 'Result for ${req.query}',
          handle: handle,
        ),
      ],
    ).writeToBuffer(),
  );
}

pb.RpcFrame _detailsReply(String id, pb.DetailsRequest req) {
  final String? handle = req.hasHandle() ? req.handle : null;
  if (handle != null && !_issuedHandles.contains(handle)) {
    return _res(id, errCode: 'stale-reference', errMessage: 'handle $handle was not issued by worker $pid');
  }
  return _res(
    id,
    ok: pb.DetailsResponse(
      metadata: pb.MangaMetadata(title: 'Details of ${req.ref.mangaId}'),
      chapters: <pb.NativeChapter>[
        pb.NativeChapter(chapterId: 'c1', sourceOrder: 0, chapterNumber: 1),
      ],
    ).writeToBuffer(),
  );
}

void _onEvent(pb.RpcFrame frame) {
  final body = Uint8List.fromList(frame.payload);
  var payloadMap = const <String, Object?>{};
  switch (frame.op) {
    case 'interaction.started':
      final e = pb.InteractionStartedEvent.fromBuffer(body);
      payloadMap = <String, Object?>{'of': e.of, if (e.hasTimeoutMs()) 'timeoutMs': e.timeoutMs.toInt()};
    case 'interaction.ended':
      final e = pb.InteractionEndedEvent.fromBuffer(body);
      payloadMap = <String, Object?>{'of': e.of, if (e.hasPausedMs()) 'pausedMs': e.pausedMs.toInt()};
    case 'host.browser.message':
      final e = pb.HostBrowserMessageEvent.fromBuffer(body);
      payloadMap = <String, Object?>{'session': e.session, 'name': e.name, 'message': e.message};
  }
  _events.add(<String, Object?>{'op': frame.op, 'payload': payloadMap});
}
