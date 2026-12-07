import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:checks/checks.dart';
import 'package:fixnum/fixnum.dart' show Int64;
import 'package:source_runtime/source_runtime.dart';
import 'package:source_runtime/src/backends/proto/worker_rpc.pb.dart' as pb;
import 'package:test/scaffolding.dart';

Future<(List<ProtocolFrame>, List<ProtocolException>)> _decode(
  List<List<int>> chunks, {
  int maxFrameBytes = protocolMaxFrameBytes,
}) async {
  final frames = <ProtocolFrame>[];
  final errors = <ProtocolException>[];
  await Stream<List<int>>.fromIterable(chunks)
      .transform(FrameDecoder(maxFrameBytes: maxFrameBytes))
      .handleError((Object e) => errors.add(e as ProtocolException))
      .forEach(frames.add);
  return (frames, errors);
}

Uint8List _prefix(Uint8List body) {
  final out = Uint8List(4 + body.length);
  ByteData.sublistView(out, 0, 4).setUint32(0, body.length);
  out.setRange(4, out.length, body);
  return out;
}

Uint8List _res(String id, Uint8List ok, {int version = 1}) => _prefix(
  pb.RpcFrame(
    version: version,
    type: pb.FrameType.FRAME_TYPE_RES,
    id: id,
    gen: Int64(1),
    ok: ok,
  ).writeToBuffer(),
);

void main() {
  group('FrameDecoder', () {
    test('reassembles a UTF-8 Protobuf frame split at every byte boundary', () async {
      final Uint8List ok = pb.HostBrowserOpenResponse(session: '漫画 🎌 é 9007199254740993').writeToBuffer();
      final Uint8List bytes = _res('1', ok);
      for (var cut = 1; cut < bytes.length; cut++) {
        final (List<ProtocolFrame> frames, List<ProtocolException> errors) = await _decode(<List<int>>[
          bytes.sublist(0, cut),
          bytes.sublist(cut),
        ]);
        check(errors).isEmpty();
        final decoded = pb.HostBrowserOpenResponse.fromBuffer(frames.single.ok!);
        check(decoded.session).equals('漫画 🎌 é 9007199254740993');
      }
    });

    test('emits every frame from a single read', () async {
      final (List<ProtocolFrame> frames, _) = await _decode(<List<int>>[
        <int>[..._res('1', emptyProtoBytes), ..._res('2', emptyProtoBytes)],
      ]);
      check(frames.map((ProtocolFrame f) => f.id)).deepEquals(<String>['1', '2']);
    });

    test('rejects an unknown protocol version', () async {
      final (_, List<ProtocolException> errors) = await _decode(<List<int>>[_res('1', emptyProtoBytes, version: 2)]);
      check(errors.single.kind).equals(ProtocolViolationKind.unknownVersion);
    });

    test('rejects non-protocol stdout text', () async {
      final (_, List<ProtocolException> errors) = await _decode(<List<int>>[
        utf8.encode('Picked up JAVA_TOOL_OPTIONS\n'),
      ]);
      check(errors.single.kind).equals(ProtocolViolationKind.unexpectedText);
    });

    test('rejects malformed protobuf and truncated frames', () async {
      final (_, List<ProtocolException> badProto) = await _decode(<List<int>>[
        _prefix(Uint8List.fromList(<int>[0xFF, 0xFF, 0xFF])),
      ]);
      check(badProto.single.kind).equals(ProtocolViolationKind.malformed);

      final Uint8List full = _res('1', emptyProtoBytes);
      final (_, List<ProtocolException> truncated) = await _decode(<List<int>>[full.sublist(0, full.length - 1)]);
      check(truncated.single.kind).equals(ProtocolViolationKind.malformed);
    });

    test('rejects a frame missing required fields', () async {
      final (_, List<ProtocolException> errors) = await _decode(<List<int>>[
        _prefix(pb.RpcFrame(version: 1, type: pb.FrameType.FRAME_TYPE_RES).writeToBuffer()),
      ]);
      check(errors.single.kind).equals(ProtocolViolationKind.malformed);
    });

    test('fails an oversized frame immediately from its length header', () async {
      final controller = StreamController<List<int>>();
      final errors = <ProtocolException>[];
      final frames = <ProtocolFrame>[];
      final Future<void> done = controller.stream
          .transform(const FrameDecoder(maxFrameBytes: 64))
          .handleError((Object e) => errors.add(e as ProtocolException))
          .forEach(frames.add);
      final header = Uint8List(4);
      ByteData.sublistView(header).setUint32(0, 128);
      controller.add(header);
      await Future<void>.delayed(Duration.zero);
      check(errors.single.kind).equals(ProtocolViolationKind.oversized);
      await controller.close();
      await done;
      check(frames).isEmpty();
    });

    test('accepts a frame of exactly the limit', () async {
      final Uint8List framed = _res('1', emptyProtoBytes);
      final (List<ProtocolFrame> frames, List<ProtocolException> errors) = await _decode(<List<int>>[
        framed,
      ], maxFrameBytes: framed.length - 4);
      check(errors).isEmpty();
      check(frames).length.equals(1);
    });
  });

  group('encodeFrame', () {
    test('round-trips through the decoder with its 4-byte length prefix', () async {
      final Uint8List payload = pb.HostBrowserLoadRequest(session: 's1', url: 'https://example.org/').writeToBuffer();
      final Uint8List bytes = encodeFrame(
        ProtocolFrame(
          type: FrameType.reverseRequest,
          id: 'r1',
          generation: 3,
          op: 'host.browser.load',
          originId: '3-7',
          payload: payload,
        ),
      );
      check(ByteData.sublistView(bytes, 0, 4).getUint32(0)).equals(bytes.length - 4);
      final (List<ProtocolFrame> frames, _) = await _decode(<List<int>>[bytes]);
      final ProtocolFrame f = frames.single;
      check(f.type).equals(FrameType.reverseRequest);
      check(f.originId).equals('3-7');
      check(f.generation).equals(3);
      check(pb.HostBrowserLoadRequest.fromBuffer(f.payload!).url).equals('https://example.org/');
    });

    test('fails visibly above the limit instead of truncating', () {
      check(
            () => encodeFrame(
              ProtocolFrame(
                type: FrameType.request,
                id: '1',
                generation: 1,
                op: 'echo',
                payload: Uint8List(200),
              ),
              maxFrameBytes: 100,
            ),
          )
          .throws<ProtocolException>()
          .has((ProtocolException e) => e.kind, 'kind')
          .equals(ProtocolViolationKind.oversized);
    });

    test('the default limit is 16 MiB', () {
      check(protocolMaxFrameBytes).equals(16 * 1024 * 1024);
    });
  });
}
