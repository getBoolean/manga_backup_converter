/// Worker protocol version 1 (KTD4): length-prefixed binary Protobuf frames
/// (`proto/worker_rpc.proto`) on stdin/stdout, Binder, or in-VM channels.
///
/// Each frame on a byte stream is:
///   `[4-byte big-endian uint32 length][length bytes of serialized pb.RpcFrame]`
///
/// Logs go to stderr only; any unexpected stdout text fails visibly.
library;

import 'dart:async';
import 'dart:typed_data';

import 'package:fixnum/fixnum.dart' show Int64;
import 'package:protobuf/protobuf.dart' show InvalidProtocolBufferException;
import 'package:source_runtime/src/backends/proto/worker_rpc.pb.dart' as pb;
import 'package:source_runtime/src/contracts/outcome.dart';

export 'package:source_runtime/src/backends/proto/worker_rpc.pb.dart'
    show
        HostBrowserCookiesResponse,
        HostBrowserEvaluateRequest,
        HostBrowserEvaluateResponse,
        HostBrowserGetCookiesRequest,
        HostBrowserLoadDataRequest,
        HostBrowserLoadRequest,
        HostBrowserMessageEvent,
        HostBrowserOpenRequest,
        HostBrowserOpenResponse,
        HostBrowserPageResponse,
        HostBrowserSessionRequest,
        HostBrowserSetCookieRequest,
        HostBrowserSetMessageHandlerRequest,
        HostBrowserSetUserAgentRequest,
        HostBrowserShowResponse,
        InteractionEndedEvent,
        InteractionStartedEvent,
        RpcError;
export 'package:source_runtime/src/backends/protocol_payloads.dart';

/// Protocol version spoken by this supervisor: the envelope's `version`.
const int protocolVersion = 1;

/// Maximum encoded frame size, 4-byte length prefix excluded (KTD4: 16 MiB).
const int protocolMaxFrameBytes = 16 * 1024 * 1024;

/// Empty protobuf payload bytes.
final Uint8List emptyProtoBytes = Uint8List(0);

/// Frame kinds.
enum FrameType {
  request('req', pb.FrameType.FRAME_TYPE_REQ),
  response('res', pb.FrameType.FRAME_TYPE_RES),
  cancel('cancel', pb.FrameType.FRAME_TYPE_CANCEL),
  reverseRequest('rreq', pb.FrameType.FRAME_TYPE_RREQ),
  reverseResponse('rres', pb.FrameType.FRAME_TYPE_RRES),
  event('event', pb.FrameType.FRAME_TYPE_EVENT);

  const FrameType(this.wire, this.proto);

  final String wire;
  final pb.FrameType proto;

  static FrameType? fromProto(pb.FrameType proto) {
    for (final FrameType t in values) {
      if (t.proto == proto) return t;
    }
    return null;
  }
}

/// Categories of protocol violation. Each fails the worker session visibly.
enum ProtocolViolationKind {
  malformed,
  oversized,
  unknownVersion,
  unexpectedText,
  wrongGeneration,
  unknownReply,
  orphanedReverseRequest,
  unexpectedFrame,
}

/// A protocol violation, raised by the codec or the supervisor.
final class ProtocolException implements Exception {
  const ProtocolException(this.kind, this.message);

  final ProtocolViolationKind kind;
  final String message;

  @override
  String toString() => 'ProtocolException(${kind.name}): $message';
}

/// Converts between domain [SourceFailure] and Protobuf [pb.RpcError].
pb.RpcError rpcErrorFromFailure(SourceFailure failure) => pb.RpcError(
  code: failure.code,
  message: failure.message,
  operation: failure is CapabilityUnavailableFailure ? failure.operation : null,
  trust: failure is TrustFailure ? failure.reason.wire : null,
);

/// Decodes a Protobuf [pb.RpcError] into a domain [SourceFailure].
SourceFailure failureFromRpcError(pb.RpcError error) => SourceFailure.fromWire(
  error.code.isEmpty ? 'source-error' : error.code,
  error.message.isEmpty ? (error.code.isEmpty ? 'source-error' : error.code) : error.message,
  operation: error.hasOperation() ? error.operation : null,
  trust: error.hasTrust() ? error.trust : null,
);

/// One decoded RPC frame.
final class ProtocolFrame {
  const ProtocolFrame({
    required this.type,
    required this.id,
    required this.generation,
    this.op,
    this.packageId,
    this.originId,
    this.payload,
    this.ok,
    this.error,
  });

  /// Validates and decodes a serialized [pb.RpcFrame].
  factory ProtocolFrame.fromBuffer(Uint8List bytes) {
    final pb.RpcFrame raw;
    try {
      raw = pb.RpcFrame.fromBuffer(bytes);
    } on InvalidProtocolBufferException catch (e) {
      throw ProtocolException(ProtocolViolationKind.malformed, 'Invalid protobuf frame: ${e.message}');
    }
    if (raw.version != protocolVersion) {
      throw ProtocolException(ProtocolViolationKind.unknownVersion, 'Unsupported protocol version ${raw.version}');
    }
    final FrameType? type = FrameType.fromProto(raw.type);
    if (type == null || raw.id.isEmpty) {
      throw const ProtocolException(ProtocolViolationKind.malformed, 'Frame is missing type or id');
    }
    final bool isPayloadCarrier =
        type == FrameType.request || type == FrameType.reverseRequest || type == FrameType.event;
    final bool isReply = type == FrameType.response || type == FrameType.reverseResponse;
    return ProtocolFrame(
      type: type,
      id: raw.id,
      generation: raw.gen.toInt(),
      op: raw.hasOp() ? raw.op : null,
      packageId: raw.hasPkg() ? raw.pkg : null,
      originId: raw.hasOf() ? raw.of : null,
      payload: raw.hasPayload() ? Uint8List.fromList(raw.payload) : (isPayloadCarrier ? emptyProtoBytes : null),
      ok: raw.hasOk() ? Uint8List.fromList(raw.ok) : (isReply && !raw.hasErr() ? emptyProtoBytes : null),
      error: raw.hasErr() ? raw.err : null,
    );
  }

  final FrameType type;
  final String id;
  final int generation;
  final String? op;
  final String? packageId;
  final String? originId;
  final Uint8List? payload;
  final Uint8List? ok;
  final pb.RpcError? error;

  pb.RpcFrame toProto() => pb.RpcFrame(
    version: protocolVersion,
    type: type.proto,
    id: id,
    gen: Int64(generation),
    op: op,
    pkg: packageId,
    of: originId,
    payload: payload,
    ok: ok,
    err: error,
  );

  Uint8List writeToBuffer() => toProto().writeToBuffer();
}

/// Encodes [frame] with its 4-byte big-endian uint32 length prefix, failing
/// visibly if the serialized body exceeds [maxFrameBytes].
Uint8List encodeFrame(ProtocolFrame frame, {int maxFrameBytes = protocolMaxFrameBytes}) {
  final Uint8List body = frame.writeToBuffer();
  if (body.length > maxFrameBytes) {
    throw ProtocolException(
      ProtocolViolationKind.oversized,
      'Frame of ${body.length} bytes exceeds the $maxFrameBytes-byte limit',
    );
  }
  final out = Uint8List(4 + body.length);
  ByteData.sublistView(out, 0, 4).setUint32(0, body.length);
  out.setRange(4, out.length, body);
  return out;
}

/// Decodes a byte stream of 4-byte big-endian length-prefixed [pb.RpcFrame]s.
final class FrameDecoder extends StreamTransformerBase<List<int>, ProtocolFrame> {
  const FrameDecoder({this.maxFrameBytes = protocolMaxFrameBytes});

  final int maxFrameBytes;

  @override
  Stream<ProtocolFrame> bind(Stream<List<int>> stream) {
    final buffer = BytesBuilder(copy: false);
    var failed = false;
    return stream.transform(
      StreamTransformer<List<int>, ProtocolFrame>.fromHandlers(
        handleData: (List<int> chunk, EventSink<ProtocolFrame> sink) {
          if (failed || chunk.isEmpty) return;
          buffer.add(chunk);
          while (buffer.length >= 4) {
            final Uint8List data = buffer.takeBytes();
            final int length = ByteData.sublistView(data, 0, 4).getUint32(0);
            if (length == 0) {
              failed = true;
              sink.addError(const ProtocolException(ProtocolViolationKind.malformed, 'Empty frame (length 0)'));
              return;
            }
            if (length > maxFrameBytes) {
              failed = true;
              if (_looksLikeAsciiText(data)) {
                final String preview = String.fromCharCodes(data.take(80)).replaceAll('\n', ' ').trim();
                sink.addError(
                  ProtocolException(ProtocolViolationKind.unexpectedText, 'Unexpected stdout text: "$preview"'),
                );
              } else {
                sink.addError(
                  ProtocolException(
                    ProtocolViolationKind.oversized,
                    'Frame of $length bytes exceeds the $maxFrameBytes-byte limit',
                  ),
                );
              }
              return;
            }
            if (data.length < 4 + length) {
              buffer.add(data);
              return;
            }
            final frameBytes = Uint8List.sublistView(data, 4, 4 + length);
            if (data.length > 4 + length) {
              buffer.add(Uint8List.sublistView(data, 4 + length));
            }
            try {
              sink.add(ProtocolFrame.fromBuffer(frameBytes));
            } on ProtocolException catch (e) {
              sink.addError(e);
            }
          }
        },
        handleDone: (EventSink<ProtocolFrame> sink) {
          if (!failed && buffer.isNotEmpty) {
            sink.addError(
              const ProtocolException(ProtocolViolationKind.malformed, 'Stream ended inside an incomplete frame'),
            );
          }
          sink.close();
        },
      ),
    );
  }

  static bool _looksLikeAsciiText(Uint8List data) {
    for (var i = 0; i < 4 && i < data.length; i++) {
      final int b = data[i];
      if (b != 0x09 && b != 0x0A && b != 0x0D && (b < 0x20 || b > 0x7E)) return false;
    }
    return true;
  }
}
