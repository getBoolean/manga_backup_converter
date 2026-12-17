import 'dart:async';
import 'dart:typed_data';

import 'package:protobuf/protobuf.dart' show InvalidProtocolBufferException;
import 'package:source_runtime/src/backends/proto/worker_rpc.pb.dart' as pb;
import 'package:source_runtime/src/backends/protocol.dart';
import 'package:source_runtime/src/backends/worker_types.dart';
import 'package:source_runtime/src/contracts/browser_port.dart';
import 'package:source_runtime/src/contracts/identity.dart';
import 'package:source_runtime/src/contracts/outcome.dart';

/// Resolves the identity a worker package may open a browser session for.
/// Returns `null` to refuse (a package may not claim another's identity).
typedef BrowserSourceResolver = SourceIdentity? Function(String? packageId, String sourceId);

/// Sends a worker-bound event, normally `WorkerSupervisor.sendEvent`.
typedef WorkerEventSink = void Function(String op, Uint8List payload, {required int generation});

/// Serves KTD4 `host.browser.*` reverse requests of one worker from a
/// [BrowserPort], decoding/encoding typed Protobuf messages.
class BrowserReverseBridge {
  BrowserReverseBridge({
    required this.port,
    required this.resolveSource,
    this.interactionTimeout,
    this.emitEvent,
    this.onLog,
  });

  /// The worker-bound event `op` for page script messages.
  static const String messageOp = 'host.browser.message';

  /// Every `host.browser.*` reverse operation name.
  static const List<String> operations = <String>[
    'host.browser.open',
    'host.browser.load',
    'host.browser.loadData',
    'host.browser.evaluate',
    'host.browser.setMessageHandler',
    'host.browser.getCookies',
    'host.browser.setCookie',
    'host.browser.setUserAgent',
    'host.browser.show',
    'host.browser.close',
    'host.browser.endInteraction',
  ];

  final BrowserPort port;
  final BrowserSourceResolver resolveSource;
  final Duration? interactionTimeout;
  WorkerEventSink? emitEvent;
  final void Function(String line)? onLog;

  final Map<String, _Entry> _sessions = <String, _Entry>{};
  int _validFrom = 0;
  bool _closed = false;

  Iterable<String> get openSessionIds => _sessions.keys;

  bool _isFenced(int generation) => _closed || generation < _validFrom;

  /// Handles one reverse request; suitable as a [ReverseRequestHandler].
  Future<SourceOutcome<Uint8List>> handle(ReverseRequest request) async {
    if (!operations.contains(request.op)) {
      return SourceFailed<Uint8List>(CapabilityUnavailableFailure(request.op, 'Unknown browser operation'));
    }
    if (_isFenced(request.generation)) {
      return SourceFailed<Uint8List>(CancelledFailure('Generation ${request.generation} is fenced'));
    }
    try {
      if (request.op == 'host.browser.open') {
        final req = pb.HostBrowserOpenRequest.fromBuffer(request.payload);
        if (req.sourceId.isEmpty) throw const FormatException('Missing sourceId');
        return await _open(
          sourceId: req.sourceId,
          userAgent: req.hasUserAgent() ? req.userAgent : null,
          request: request,
        );
      }
      return await _dispatchSession(request);
    } on InvalidProtocolBufferException catch (e) {
      return SourceFailed<Uint8List>(ProtocolViolationFailure('Malformed ${request.op}: ${e.message}'));
    } on FormatException catch (e) {
      return SourceFailed<Uint8List>(ProtocolViolationFailure('Malformed ${request.op}: ${e.message}'));
    }
  }

  Future<SourceOutcome<Uint8List>> _open({
    required String sourceId,
    required String? userAgent,
    required ReverseRequest request,
  }) async {
    final SourceIdentity? source = resolveSource(request.packageId, sourceId);
    if (source == null) {
      return SourceFailed<Uint8List>(
        CapabilityUnavailableFailure(request.op, 'Package may not open a browser session for that source'),
      );
    }
    final BrowserOutcome<BrowserSession> opened = await port.openSession(
      BrowserSessionRequest(source: source, generation: request.generation, userAgent: userAgent),
      cancel: request.cancel,
    );
    if (opened case BrowserCompleted<BrowserSession>(value: final BrowserSession session)) {
      if (_isFenced(request.generation)) {
        await _closeOwned(session, 'late open');
        return SourceFailed<Uint8List>(CancelledFailure('Generation ${request.generation} is fenced'));
      }
      _sessions[session.id] = _Entry(session, request.packageId);
    }
    return _map(opened, (BrowserSession s) => pb.HostBrowserOpenResponse(session: s.id).writeToBuffer());
  }

  _Entry? _entry(String sessionId, ReverseRequest request) {
    final _Entry? entry = _sessions[sessionId];
    if (entry == null || entry.packageId != request.packageId || entry.session.generation != request.generation) {
      return null;
    }
    return entry;
  }

  Future<SourceOutcome<Uint8List>> _dispatchSession(ReverseRequest request) async {
    Future<SourceOutcome<Uint8List>> withSession(
      String sessionId,
      FutureOr<SourceOutcome<Uint8List>> Function(_Entry entry) body,
    ) async {
      if (sessionId.isEmpty) throw const FormatException('Missing session');
      final _Entry? entry = _entry(sessionId, request);
      if (entry == null) {
        return SourceFailed<Uint8List>(CancelledFailure('Unknown or foreign browser session $sessionId'));
      }
      return body(entry);
    }

    switch (request.op) {
      case 'host.browser.load':
        final req = pb.HostBrowserLoadRequest.fromBuffer(request.payload);
        if (req.url.isEmpty) throw const FormatException('Missing url');
        final Uri uri = Uri.parse(req.url);
        return withSession(
          req.session,
          (_Entry e) async => _map(
            await e.session.loadUrl(uri, headers: req.headers, cancel: request.cancel),
            _page,
          ),
        );
      case 'host.browser.loadData':
        final req = pb.HostBrowserLoadDataRequest.fromBuffer(request.payload);
        if (req.baseUrl.isEmpty) throw const FormatException('Missing baseUrl');
        final Uri base = Uri.parse(req.baseUrl);
        return withSession(
          req.session,
          (_Entry e) async => _map(
            await e.session.loadData(req.html, baseUrl: base, cancel: request.cancel),
            _page,
          ),
        );
      case 'host.browser.evaluate':
        final req = pb.HostBrowserEvaluateRequest.fromBuffer(request.payload);
        return withSession(
          req.session,
          (_Entry e) async => _evaluated(await e.session.evaluate(req.script, cancel: request.cancel)),
        );
      case 'host.browser.setMessageHandler':
        final req = pb.HostBrowserSetMessageHandlerRequest.fromBuffer(request.payload);
        return withSession(
          req.session,
          (_Entry e) async => _map(
            await e.session.setMessageHandler(
              req.name,
              req.enabled ? _messageSink(e.session.id, req.name, request.generation) : null,
            ),
            _empty,
          ),
        );
      case 'host.browser.getCookies':
        final req = pb.HostBrowserGetCookiesRequest.fromBuffer(request.payload);
        final Uri uri = Uri.parse(req.url);
        return withSession(
          req.session,
          (_Entry e) async => _map(
            await e.session.getCookies(uri, cancel: request.cancel),
            (List<BrowserCookie> cookies) => pb.HostBrowserCookiesResponse(
              cookies: <pb.BrowserCookie>[for (final BrowserCookie c in cookies) browserCookieToProto(c)],
            ).writeToBuffer(),
          ),
        );
      case 'host.browser.setCookie':
        final req = pb.HostBrowserSetCookieRequest.fromBuffer(request.payload);
        if (!req.hasCookie() || req.cookie.name.isEmpty) throw const FormatException('Missing cookie');
        final Uri uri = Uri.parse(req.url);
        final BrowserCookie cookie = browserCookieFromProto(req.cookie);
        return withSession(
          req.session,
          (_Entry e) async => _map(
            await e.session.setCookie(uri, cookie, cancel: request.cancel),
            _empty,
          ),
        );
      case 'host.browser.setUserAgent':
        final req = pb.HostBrowserSetUserAgentRequest.fromBuffer(request.payload);
        return withSession(
          req.session,
          (_Entry e) async => _map(
            await e.session.setUserAgent(req.userAgent, cancel: request.cancel),
            _empty,
          ),
        );
      case 'host.browser.show':
        final req = pb.HostBrowserSessionRequest.fromBuffer(request.payload);
        return withSession(req.session, (_Entry e) async {
          final Duration? timeout = request.interactionTimeout ?? interactionTimeout;
          if (timeout == null) {
            return SourceFailed<Uint8List>(
              CapabilityUnavailableFailure(request.op, 'No interaction timeout is configured'),
            );
          }
          return _show(e, timeout, request);
        });
      case 'host.browser.endInteraction':
        final req = pb.HostBrowserSessionRequest.fromBuffer(request.payload);
        return withSession(req.session, _endInteraction);
      case 'host.browser.close':
        final req = pb.HostBrowserSessionRequest.fromBuffer(request.payload);
        return withSession(req.session, (_Entry e) async => _map(await _closeSession(e.session.id, e.session), _empty));
      default:
        return SourceFailed<Uint8List>(CapabilityUnavailableFailure(request.op, 'Unknown browser operation'));
    }
  }

  Future<SourceOutcome<Uint8List>> _show(_Entry entry, Duration timeout, ReverseRequest request) async {
    final completion = Completer<void>();
    entry.completions.add(completion);
    try {
      return _map(
        await showBrowserInteraction(
          entry.session,
          timeout: timeout,
          completion: completion.future,
          cancel: request.cancel,
        ),
        (BrowserInteractionEnd end) => pb.HostBrowserShowResponse(outcome: end.wire).writeToBuffer(),
      );
    } finally {
      entry.completions.remove(completion);
    }
  }

  SourceOutcome<Uint8List> _endInteraction(_Entry entry) {
    if (entry.completions.isEmpty) {
      return SourceFailed<Uint8List>(CancelledFailure('No interaction is shown in session ${entry.session.id}'));
    }
    for (final Completer<void> c in entry.completions.toList()) {
      if (!c.isCompleted) c.complete();
    }
    return SourceSuccess<Uint8List>(emptyProtoBytes);
  }

  SourceOutcome<Uint8List> _evaluated(BrowserOutcome<String> outcome) => switch (outcome) {
    BrowserScriptError<String>(:final String message) => SourceSuccess<Uint8List>(
      pb.HostBrowserEvaluateResponse(result: 'null', scriptError: message).writeToBuffer(),
    ),
    _ => _map(outcome, (String r) => pb.HostBrowserEvaluateResponse(result: r).writeToBuffer()),
  };

  void Function(String message)? _messageSink(String session, String name, int generation) {
    final WorkerEventSink? sink = emitEvent;
    if (sink == null) return null;
    return (String message) {
      if (_isFenced(generation)) return;
      sink(
        messageOp,
        pb.HostBrowserMessageEvent(session: session, name: name, message: message).writeToBuffer(),
        generation: generation,
      );
    };
  }

  Future<void> _closeOwned(BrowserSession session, String why) async {
    _sessions.remove(session.id);
    final BrowserOutcome<void> outcome = await session.close();
    if (outcome is BrowserCompleted<void>) return;
    onLog?.call('[browser] closing session ${session.id} of ${session.source} ($why) did not complete: $outcome');
  }

  Future<BrowserOutcome<void>> _closeSession(String id, BrowserSession session) {
    _sessions.remove(id);
    return session.close();
  }

  Future<void> fence(int validFrom) async {
    if (validFrom > _validFrom) _validFrom = validFrom;
    final stale = <BrowserSession>[
      for (final _Entry e in _sessions.values)
        if (e.session.generation < _validFrom) e.session,
    ];
    await Future.wait(<Future<void>>[
      for (final BrowserSession s in stale) _closeOwned(s, 'generation ${s.generation} fenced'),
    ]);
  }

  Future<void> close() async {
    _closed = true;
    await closeAll();
  }

  Future<void> closeAll() async {
    final sessions = <BrowserSession>[for (final _Entry e in _sessions.values) e.session];
    _sessions.clear();
    await Future.wait(<Future<void>>[for (final BrowserSession s in sessions) _closeOwned(s, 'bridge closed')]);
  }

  static Uint8List _page(BrowserPage page) =>
      pb.HostBrowserPageResponse(finalUrl: page.finalUrl.toString(), status: page.statusCode).writeToBuffer();

  static Uint8List _empty(void _) => emptyProtoBytes;

  static SourceOutcome<Uint8List> _map<T>(
    BrowserOutcome<T> outcome,
    Uint8List Function(T value) onValue,
  ) => switch (outcome) {
    BrowserCompleted<T>(:final T value) => SourceSuccess<Uint8List>(onValue(value)),
    BrowserCancelled<T>(:final String reason) => SourceFailed<Uint8List>(CancelledFailure(reason)),
    BrowserInteractionRequired<T>(:final String reason) => SourceFailed<Uint8List>(InteractionRequiredFailure(reason)),
    BrowserCapabilityUnavailable<T>(:final String operation, :final String reason) => SourceFailed<Uint8List>(
      CapabilityUnavailableFailure(operation, reason),
    ),
    BrowserNavigationFailed<T>(:final Uri url, :final String reason) => SourceFailed<Uint8List>(
      SourceErrorFailure('Navigation to $url failed: $reason'),
    ),
    BrowserScriptError<T>(:final String message) => SourceFailed<Uint8List>(
      SourceErrorFailure('Script error: $message'),
    ),
  };
}

final class _Entry {
  _Entry(this.session, this.packageId);

  final BrowserSession session;
  final String? packageId;
  final Set<Completer<void>> completions = <Completer<void>>{};
}
