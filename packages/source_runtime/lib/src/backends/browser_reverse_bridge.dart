import 'dart:async';

import 'package:source_runtime/src/backends/worker_supervisor.dart';
import 'package:source_runtime/src/contracts/browser_port.dart';
import 'package:source_runtime/src/contracts/identity.dart';
import 'package:source_runtime/src/contracts/outcome.dart';

/// Resolves the identity a worker package may open a browser session for.
/// Returns `null` to refuse (a package may not claim another's identity).
typedef BrowserSourceResolver = SourceIdentity? Function(String? packageId, String sourceId);

/// Sends a worker-bound event, normally [WorkerSupervisor.sendEvent].
typedef WorkerEventSink = void Function(String op, Map<String, Object?> payload, {required int generation});

/// Serves KTD4 `host.browser.*` reverse requests of one worker from a
/// [BrowserPort].
///
/// Sessions are scoped to the package and worker generation that opened them.
/// Wire [fence] to [WorkerSupervisor.onGenerationFenced] and call [close] when
/// the owning conversion scope ends.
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

  /// Every `host.browser.*` reverse operation name (wire order).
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

  /// Bound on `host.browser.show` when [ReverseRequest.interactionTimeout] is
  /// absent.
  final Duration? interactionTimeout;
  WorkerEventSink? emitEvent;

  /// Receives a line when an owned session fails to close cleanly (KTD20).
  final void Function(String line)? onLog;

  final Map<String, _Entry> _sessions = <String, _Entry>{};
  int _validFrom = 0;
  bool _closed = false;

  /// IDs of the sessions currently open through this bridge.
  Iterable<String> get openSessionIds => _sessions.keys;

  bool _isFenced(int generation) => _closed || generation < _validFrom;

  /// Handles one reverse request; suitable as a [ReverseRequestHandler].
  Future<SourceOutcome<Map<String, Object?>>> handle(ReverseRequest request) async {
    if (!operations.contains(request.op)) {
      return SourceFailed<Map<String, Object?>>(
        CapabilityUnavailableFailure(request.op, 'Unknown browser operation'),
      );
    }
    try {
      _validate(request.op, request.payload);
    } on FormatException catch (e) {
      return SourceFailed<Map<String, Object?>>(ProtocolViolationFailure('Malformed ${request.op}: ${e.message}'));
    }
    if (_isFenced(request.generation)) {
      return SourceFailed<Map<String, Object?>>(CancelledFailure('Generation ${request.generation} is fenced'));
    }
    if (request.op == 'host.browser.open') {
      return _open(
        sourceId: _string(request.payload, 'sourceId'),
        userAgent: _optString(request.payload, 'userAgent'),
        request: request,
      );
    }
    return _onSession(_string(request.payload, 'session'), request);
  }

  static void _validate(String op, Map<String, Object?> p) {
    if (op == 'host.browser.open') {
      _string(p, 'sourceId');
      _optString(p, 'userAgent');
      return;
    }
    _string(p, 'session');
    switch (op) {
      case 'host.browser.load':
        _uri(p, 'url');
        if (p['headers'] != null) _stringMap(p, 'headers');
      case 'host.browser.loadData':
        _string(p, 'html');
        _uri(p, 'baseUrl');
      case 'host.browser.evaluate':
        _string(p, 'script');
      case 'host.browser.setMessageHandler':
        _string(p, 'name');
        _bool(p, 'enabled');
      case 'host.browser.getCookies':
        _uri(p, 'url');
      case 'host.browser.setCookie':
        _uri(p, 'url');
        _cookie(_object(p, 'cookie'));
      case 'host.browser.setUserAgent':
        _string(p, 'userAgent');
      case 'host.browser.show' || 'host.browser.endInteraction' || 'host.browser.close':
        break;
    }
  }

  Future<SourceOutcome<Map<String, Object?>>> _open({
    required String sourceId,
    required String? userAgent,
    required ReverseRequest request,
  }) async {
    final SourceIdentity? source = resolveSource(request.packageId, sourceId);
    if (source == null) {
      return SourceFailed<Map<String, Object?>>(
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
        return SourceFailed<Map<String, Object?>>(CancelledFailure('Generation ${request.generation} is fenced'));
      }
      _sessions[session.id] = _Entry(session, request.packageId);
    }
    return _map(opened, (BrowserSession s) => <String, Object?>{'session': s.id});
  }

  Future<SourceOutcome<Map<String, Object?>>> _onSession(String sessionId, ReverseRequest request) async {
    final _Entry? entry = _sessions[sessionId];
    if (entry == null || entry.packageId != request.packageId || entry.session.generation != request.generation) {
      return SourceFailed<Map<String, Object?>>(CancelledFailure('Unknown or foreign browser session $sessionId'));
    }
    final BrowserSession s = entry.session;
    final Map<String, Object?> p = request.payload;
    return switch (request.op) {
      'host.browser.load' => _map(
        await s.loadUrl(
          _uri(p, 'url'),
          headers: p['headers'] == null ? const <String, String>{} : _stringMap(p, 'headers'),
          cancel: request.cancel,
        ),
        _page,
      ),
      'host.browser.loadData' => _map(
        await s.loadData(_string(p, 'html'), baseUrl: _uri(p, 'baseUrl'), cancel: request.cancel),
        _page,
      ),
      'host.browser.evaluate' => _evaluated(await s.evaluate(_string(p, 'script'), cancel: request.cancel)),
      'host.browser.setMessageHandler' => _map(
        await s.setMessageHandler(
          _string(p, 'name'),
          _bool(p, 'enabled') ? _messageSink(s.id, _string(p, 'name'), request.generation) : null,
        ),
        _empty,
      ),
      'host.browser.getCookies' => _map(
        await s.getCookies(_uri(p, 'url'), cancel: request.cancel),
        (List<BrowserCookie> cookies) => <String, Object?>{
          'cookies': <Object?>[for (final BrowserCookie c in cookies) c.toJson()],
        },
      ),
      'host.browser.setCookie' => _map(
        await s.setCookie(_uri(p, 'url'), _cookie(_object(p, 'cookie')), cancel: request.cancel),
        _empty,
      ),
      'host.browser.setUserAgent' => _map(
        await s.setUserAgent(_string(p, 'userAgent'), cancel: request.cancel),
        _empty,
      ),
      'host.browser.show' => switch (request.interactionTimeout ?? interactionTimeout) {
        null => SourceFailed<Map<String, Object?>>(
          CapabilityUnavailableFailure(request.op, 'No interaction timeout is configured'),
        ),
        final Duration timeout => await _show(entry, timeout, request),
      },
      'host.browser.endInteraction' => _endInteraction(entry),
      'host.browser.close' => _map(await _closeSession(s.id, s), _empty),
      _ => SourceFailed<Map<String, Object?>>(CapabilityUnavailableFailure(request.op, 'Unknown browser operation')),
    };
  }

  Future<SourceOutcome<Map<String, Object?>>> _show(_Entry entry, Duration timeout, ReverseRequest request) async {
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
        (BrowserInteractionEnd end) => <String, Object?>{'outcome': end.wire},
      );
    } finally {
      entry.completions.remove(completion);
    }
  }

  SourceOutcome<Map<String, Object?>> _endInteraction(_Entry entry) {
    if (entry.completions.isEmpty) {
      return SourceFailed<Map<String, Object?>>(
        CancelledFailure('No interaction is shown in session ${entry.session.id}'),
      );
    }
    for (final Completer<void> c in entry.completions.toList()) {
      if (!c.isCompleted) c.complete();
    }
    return const SourceSuccess<Map<String, Object?>>(<String, Object?>{});
  }

  SourceOutcome<Map<String, Object?>> _evaluated(BrowserOutcome<String> outcome) => switch (outcome) {
    BrowserScriptError<String>(:final String message) => SourceSuccess<Map<String, Object?>>(<String, Object?>{
      'result': 'null',
      'scriptError': message,
    }),
    _ => _map(outcome, (String r) => <String, Object?>{'result': r}),
  };

  void Function(String message)? _messageSink(String session, String name, int generation) {
    final WorkerEventSink? sink = emitEvent;
    if (sink == null) return null;
    return (String message) {
      if (_isFenced(generation)) return;
      sink(
        messageOp,
        <String, Object?>{'session': session, 'name': name, 'message': message},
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

  /// Closes every session opened in a generation below [validFrom] and
  /// refuses later requests from those generations.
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

  /// Closes every session and refuses every later request. Idempotent.
  Future<void> close() async {
    _closed = true;
    await closeAll();
  }

  /// Closes every session opened through this bridge.
  Future<void> closeAll() async {
    final sessions = <BrowserSession>[for (final _Entry e in _sessions.values) e.session];
    _sessions.clear();
    await Future.wait(<Future<void>>[for (final BrowserSession s in sessions) _closeOwned(s, 'bridge closed')]);
  }

  static Map<String, Object?> _page(BrowserPage page) => <String, Object?>{
    'finalUrl': page.finalUrl.toString(),
    'status': page.statusCode,
  };

  static Map<String, Object?> _empty(void _) => const <String, Object?>{};

  static SourceOutcome<Map<String, Object?>> _map<T>(
    BrowserOutcome<T> outcome,
    Map<String, Object?> Function(T value) onValue,
  ) => switch (outcome) {
    BrowserCompleted<T>(:final T value) => SourceSuccess<Map<String, Object?>>(onValue(value)),
    BrowserCancelled<T>(:final String reason) => SourceFailed<Map<String, Object?>>(CancelledFailure(reason)),
    BrowserInteractionRequired<T>(:final String reason) => SourceFailed<Map<String, Object?>>(
      InteractionRequiredFailure(reason),
    ),
    BrowserCapabilityUnavailable<T>(:final String operation, :final String reason) =>
      SourceFailed<Map<String, Object?>>(
        CapabilityUnavailableFailure(operation, reason),
      ),
    BrowserNavigationFailed<T>(:final Uri url, :final String reason) => SourceFailed<Map<String, Object?>>(
      SourceErrorFailure('Navigation to $url failed: $reason'),
    ),
    BrowserScriptError<T>(:final String message) => SourceFailed<Map<String, Object?>>(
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

Never _bad(String key, String expected, Object? value) =>
    throw FormatException('Field "$key" must be $expected, got ${value == null ? 'null' : value.runtimeType}');

String _string(Map<String, Object?> json, String key) => switch (json[key]) {
  final String s => s,
  final Object? v => _bad(key, 'a string', v),
};

String? _optString(Map<String, Object?> json, String key) => switch (json[key]) {
  null => null,
  final String s => s,
  final Object v => _bad(key, 'a string or null', v),
};

bool _bool(Map<String, Object?> json, String key) => switch (json[key]) {
  final bool b => b,
  final Object? v => _bad(key, 'a boolean', v),
};

Map<String, Object?> _object(Map<String, Object?> json, String key) => switch (json[key]) {
  final Map<Object?, Object?> m => m.cast<String, Object?>(),
  final Object? v => _bad(key, 'an object', v),
};

Map<String, String> _stringMap(Map<String, Object?> json, String key) => <String, String>{
  for (final MapEntry<String, Object?> e in _object(json, key).entries)
    e.key: switch (e.value) {
      final String s => s,
      final Object? v => _bad('$key.${e.key}', 'a string', v),
    },
};

Uri _uri(Map<String, Object?> json, String key) => Uri.parse(_string(json, key));

BrowserCookie _cookie(Map<String, Object?> json) {
  _string(json, 'name');
  _string(json, 'value');
  return BrowserCookie.fromJson(json);
}
