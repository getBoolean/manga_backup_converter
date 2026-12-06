import 'dart:async';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:paperback_plugin_loader/src/admission.dart';
import 'package:paperback_plugin_loader/src/host/browser.dart';
import 'package:paperback_plugin_loader/src/host/network.dart';
import 'package:paperback_plugin_loader/src/paperback_runtime.dart';
import 'package:paperback_plugin_loader/src/runtime/promise_bridge.dart';
import 'package:paperback_plugin_loader/src/runtime/quickjs_runtime.dart';
import 'package:paperback_plugin_loader/src/runtime/runtime_limits.dart';
import 'package:quickjs/quickjs.dart';
import 'package:source_runtime/source_runtime.dart';

/// Runs one Paperback bundle inside a dedicated, killable Dart worker
/// [Isolate] on QuickJS-ng (matching Aidoku's `WasmIsolate` architecture).
///
/// Network fetches and browser calls (`executeInWebView`, Cloudflare bypass)
/// are serviced on the host isolate so replay clients, mocks, and platform
/// [BrowserPort]s work directly without crossing the isolate boundary.
/// Cancelling or closing adopts the worker's native [JsInterruptToken] to
/// interrupt even synchronous JS loops immediately.
final class PaperbackIsolateHost {
  PaperbackIsolateHost._(
    this._isolate,
    this._toWorker,
    this._fromWorker,
    this._onExit,
    this._http,
    this._browser,
    this._onLog,
  );

  final Isolate _isolate;
  final SendPort _toWorker;
  final ReceivePort _fromWorker;
  final ReceivePort _onExit;
  final PaperbackHttp _http;
  final PaperbackHostBrowser? _browser;
  final void Function(String line)? _onLog;

  final Map<int, Completer<SourceOutcome<Map<String, Object?>>>> _pending =
      <int, Completer<SourceOutcome<Map<String, Object?>>>>{};
  final Map<int, CancellationSource> _opCancels = <int, CancellationSource>{};
  JsInterruptToken? _interruptToken;
  int _nextId = 1;
  bool _closed = false;

  bool get isClosed => _closed;

  /// Spawns a worker isolate configured with [limits].
  static Future<PaperbackIsolateHost> spawn({
    required PaperbackRuntimeLimits limits,
    required PaperbackHttp http,
    PaperbackHostBrowser? browser,
    String userAgent = paperbackDefaultUserAgent,
    void Function(String line)? onLog,
  }) async {
    final fromWorker = ReceivePort();
    final onExit = ReceivePort();
    final ready = Completer<SendPort>();
    final Isolate isolate = await Isolate.spawn(
      _workerMain,
      <Object?>[
        fromWorker.sendPort,
        limits.memoryLimitBytes,
        limits.maxStackBytes,
        limits.operationDeadline.inMicroseconds,
        limits.jobSlice.inMicroseconds,
        browser != null,
        userAgent,
      ],
      onExit: onExit.sendPort,
      errorsAreFatal: false,
      debugName: 'paperback-source-worker',
    );
    late final PaperbackIsolateHost host;
    fromWorker.listen((Object? msg) {
      if (msg is SendPort) {
        if (!ready.isCompleted) ready.complete(msg);
        return;
      }
      if (msg is Map<Object?, Object?>) host._onWorkerMessage(msg);
    });
    onExit.listen((_) => host._onWorkerExit());
    final SendPort toWorker = await ready.future;
    return host = PaperbackIsolateHost._(isolate, toWorker, fromWorker, onExit, http, browser, onLog);
  }

  /// Loads and verifies [bytes] inside the worker isolate.
  Future<SourceOutcome<({PaperbackApiFamily family, List<PaperbackLoadedSource> sources})>> load({
    required Uint8List bytes,
    required ArtifactBinding binding,
    required SettingsPayload settings,
    required String apiFamily,
    CancellationToken? cancel,
  }) async {
    final SourceOutcome<Map<String, Object?>> reply = await _call(<String, Object?>{
      'op': 'load',
      'bytes': TransferableTypedData.fromList(<Uint8List>[bytes]),
      'binding': binding.toJson(),
      'settings': settings.toJson(),
      'apiFamily': apiFamily,
    }, cancel: cancel);
    return reply.map((Map<String, Object?> ok) {
      final PaperbackApiFamily family = PaperbackApiFamily.fromWire(ok['family']! as String)!;
      final sources = <PaperbackLoadedSource>[
        for (final Object? raw in ok['sources']! as List<Object?>)
          switch (raw! as Map<String, Object?>) {
            final Map<String, Object?> s => PaperbackLoadedSource(
              sourceId: s['sourceId']! as String,
              name: s['name']! as String,
              language: s['language'] as String?,
              version: s['version'] as String?,
            ),
          },
      ];
      return (family: family, sources: sources);
    });
  }

  Future<SourceOutcome<void>> updateSettings(SettingsPayload settings, {CancellationToken? cancel}) async {
    final SourceOutcome<Map<String, Object?>> reply = await _call(<String, Object?>{
      'op': 'updateSettings',
      'settings': settings.toJson(),
    }, cancel: cancel);
    return reply.map((_) {});
  }

  Future<SourceOutcome<PaperbackSearchPage>> search(
    String sourceId,
    String query,
    String? cursor, {
    CancellationToken? cancel,
  }) async {
    final SourceOutcome<Map<String, Object?>> reply = await _call(<String, Object?>{
      'op': 'search',
      'sourceId': sourceId,
      'query': query,
      'cursor': cursor,
    }, cancel: cancel);
    return reply.map(
      (Map<String, Object?> ok) => PaperbackSearchPage(
        items: <Map<String, Object?>>[
          for (final Object? item in ok['items']! as List<Object?>)
            Map<String, Object?>.from(item! as Map<Object?, Object?>),
        ],
        nextCursor: ok['nextCursor'] as String?,
      ),
    );
  }

  Future<SourceOutcome<Map<String, Object?>>> details(
    String sourceId,
    String mangaId, {
    CancellationToken? cancel,
  }) => _call(<String, Object?>{'op': 'details', 'sourceId': sourceId, 'mangaId': mangaId}, cancel: cancel);

  /// Interrupts any running JS immediately and kills the worker isolate.
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    _interruptToken?.request();
    _interruptToken = null;
    for (final CancellationSource c in _opCancels.values.toList()) {
      c.cancel('Paperback package closed');
    }
    _opCancels.clear();
    _failPending(const CancelledFailure('Paperback package closed'));
    _isolate.kill(priority: Isolate.immediate);
    _fromWorker.close();
    _onExit.close();
  }

  Future<SourceOutcome<Map<String, Object?>>> _call(
    Map<String, Object?> request, {
    CancellationToken? cancel,
  }) async {
    if (_closed) return const SourceFailed<Map<String, Object?>>(CancelledFailure('Paperback package closed'));
    if (cancel?.isCancelled ?? false) {
      return SourceFailed<Map<String, Object?>>(CancelledFailure(cancel!.reason ?? 'cancelled'));
    }
    final int id = _nextId++;
    final completer = Completer<SourceOutcome<Map<String, Object?>>>();
    final opCancel = CancellationSource();
    _pending[id] = completer;
    _opCancels[id] = opCancel;
    if (cancel != null) {
      unawaited(
        cancel.whenCancelled.then((_) {
          if (!completer.isCompleted) {
            opCancel.cancel(cancel.reason ?? 'cancelled');
            _interruptToken?.request();
            _toWorker.send(<String, Object?>{'op': 'cancel', 'id': id, 'reason': cancel.reason ?? 'cancelled'});
          }
        }),
      );
    }
    _toWorker.send(<String, Object?>{...request, 'id': id});
    try {
      return await completer.future;
    } finally {
      _pending.remove(id);
      _opCancels.remove(id);
    }
  }

  void _onWorkerMessage(Map<Object?, Object?> msg) {
    final kind = msg['t'] as String?;
    switch (kind) {
      case 'token':
        final addr = msg['address']! as int;
        _interruptToken = addr == 0 ? null : JsInterruptToken.fromAddress(addr);
      case 'log':
        _onLog?.call(msg['line']! as String);
      case 'reply':
        final id = msg['id']! as int;
        final Completer<SourceOutcome<Map<String, Object?>>>? c = _pending.remove(id);
        if (c == null || c.isCompleted) return;
        final Object? failure = msg['failure'];
        if (failure is SourceFailure) {
          c.complete(SourceFailed<Map<String, Object?>>(failure));
        } else {
          c.complete(
            SourceSuccess<Map<String, Object?>>(Map<String, Object?>.from(msg['ok']! as Map<Object?, Object?>)),
          );
        }
      case 'host':
        unawaited(_handleHostCall(msg));
    }
  }

  Future<void> _handleHostCall(Map<Object?, Object?> msg) async {
    final callId = msg['callId']! as int;
    final opId = msg['opId']! as int;
    final kind = msg['kind']! as String;
    final CancellationToken cancel = _opCancels[opId]?.token ?? CancellationToken.none;
    try {
      final Map<String, Object?> result;
      switch (kind) {
        case 'fetch':
          final int missesBefore = _http.captureMisses.length;
          result = await _http.exchange(
            Map<String, Object?>.from(msg['wire']! as Map<Object?, Object?>),
            maxBodyBytes: msg['maxBodyBytes']! as int,
          );
          if (_http.captureMisses.length > missesBefore) {
            throw PaperbackBrowserException(
              SourceErrorFailure('No committed capture for: ${_http.captureMisses.sublist(missesBefore).join(', ')}'),
            );
          }
        case 'webview':
          final PaperbackHostBrowser? b = _browser;
          if (b == null) {
            throw const PaperbackBrowserException(
              CapabilityUnavailableFailure('executeInWebView', 'No browser port on this host'),
            );
          }
          result = await b.executeInWebView(
            msg['sourceId']! as String,
            Map<String, Object?>.from(msg['spec']! as Map<Object?, Object?>),
            cancel,
          );
        case 'cloudflareBypass':
          final PaperbackHostBrowser? b = _browser;
          if (b == null) {
            throw const PaperbackBrowserException(
              InteractionRequiredFailure('The source needs a Cloudflare bypass and this host has no browser'),
            );
          }
          result = await b.bypassCloudflare(
            msg['sourceId']! as String,
            Map<String, Object?>.from(msg['spec']! as Map<Object?, Object?>),
            cancel,
          );
        default:
          throw StateError('Unknown host call "$kind"');
      }
      if (!_closed) _toWorker.send(<String, Object?>{'op': 'hostReply', 'callId': callId, 'ok': result});
    } on PaperbackBrowserException catch (e) {
      if (!_closed) {
        _toWorker.send(<String, Object?>{'op': 'hostReply', 'callId': callId, 'failure': e.failure});
      }
    } on Object catch (e) {
      if (!_closed) {
        _toWorker.send(<String, Object?>{'op': 'hostReply', 'callId': callId, 'error': '$e'});
      }
    }
  }

  void _onWorkerExit() {
    _interruptToken = null;
    if (_closed) return;
    _closed = true;
    _failPending(const RuntimeUnavailableFailure('Paperback worker isolate exited unexpectedly'));
    _fromWorker.close();
    _onExit.close();
  }

  void _failPending(SourceFailure failure) {
    for (final Completer<SourceOutcome<Map<String, Object?>>> c in _pending.values.toList()) {
      if (!c.isCompleted) c.complete(SourceFailed<Map<String, Object?>>(failure));
    }
    _pending.clear();
  }
}

void _workerMain(List<Object?> init) {
  final toHost = init[0]! as SendPort;
  final limits = PaperbackRuntimeLimits(
    memoryLimitBytes: init[1]! as int,
    maxStackBytes: init[2]! as int,
    operationDeadline: Duration(microseconds: init[3]! as int),
    jobSlice: Duration(microseconds: init[4]! as int),
  );
  final hasBrowser = init[5]! as bool;
  final userAgent = init[6]! as String;

  final inbox = ReceivePort();
  toHost.send(inbox.sendPort);

  final hostReplies = <int, Completer<Map<String, Object?>>>{};
  final cancels = <int, CancellationSource>{};
  var nextHostCall = 1;
  var currentOpId = 0;

  SourceJsRuntime? runtime;
  PaperbackSourceHost? host;
  var chain = Future<void>.value();

  Future<Map<String, Object?>> callHost(String kind, Map<String, Object?> args, {bool pauseDeadline = false}) async {
    final int callId = nextHostCall++;
    final completer = Completer<Map<String, Object?>>();
    hostReplies[callId] = completer;
    if (pauseDeadline) runtime?.pauseDeadline();
    toHost.send(<String, Object?>{'t': 'host', 'callId': callId, 'opId': currentOpId, 'kind': kind, ...args});
    try {
      return await completer.future;
    } finally {
      if (pauseDeadline) runtime?.resumeDeadline();
    }
  }

  Future<void> runOp(int id, Future<Map<String, Object?>> Function(CancellationToken cancel) body) async {
    final CancellationSource cancel = cancels[id] ??= CancellationSource();
    currentOpId = id;
    try {
      final Map<String, Object?> ok = await body(cancel.token);
      toHost.send(<String, Object?>{'t': 'reply', 'id': id, 'ok': ok});
    } on PaperbackRuntimeException catch (e) {
      toHost.send(<String, Object?>{'t': 'reply', 'id': id, 'failure': e.failure});
    } on Object catch (e) {
      toHost.send(<String, Object?>{'t': 'reply', 'id': id, 'failure': SourceErrorFailure('$e')});
    } finally {
      cancels.remove(id);
      if (currentOpId == id) currentOpId = 0;
    }
  }

  inbox.listen((Object? raw) {
    if (raw is! Map<Object?, Object?>) return;
    final op = raw['op']! as String;
    if (op == 'hostReply') {
      final callId = raw['callId']! as int;
      final Completer<Map<String, Object?>>? c = hostReplies.remove(callId);
      if (c == null || c.isCompleted) return;
      final Object? failure = raw['failure'];
      if (failure is SourceFailure) {
        c.completeError(PaperbackBrowserException(failure));
      } else if (raw['error'] != null) {
        c.completeError(HostCallError('${raw['error']}'));
      } else {
        c.complete(Map<String, Object?>.from(raw['ok']! as Map<Object?, Object?>));
      }
      return;
    }
    if (op == 'cancel') {
      final id = raw['id']! as int;
      cancels[id]?.cancel(raw['reason'] as String? ?? 'cancelled');
      runtime?.requestInterrupt();
      return;
    }
    final id = raw['id']! as int;
    chain = chain.then((_) async {
      switch (op) {
        case 'load':
          await runOp(id, (CancellationToken cancel) async {
            runtime?.dispose();
            final SourceJsRuntime rt = runtime = SourceJsRuntime(
              limits: limits,
              name: 'paperback',
              log: (String line) => toHost.send(<String, Object?>{'t': 'log', 'line': line}),
            );
            toHost.send(<String, Object?>{'t': 'token', 'address': rt.interruptTokenAddress});
            final PaperbackSourceHost h = host = PaperbackSourceHost(
              runtime: rt,
              fetch: (Map<String, Object?> wire, int maxBodyBytes) => callHost(
                'fetch',
                <String, Object?>{'wire': wire, 'maxBodyBytes': maxBodyBytes},
              ),
              browser: !hasBrowser
                  ? null
                  : PaperbackHostBrowser(
                      executeInWebView: (String sourceId, Map<String, Object?> spec, CancellationToken _) => callHost(
                        'webview',
                        <String, Object?>{'sourceId': sourceId, 'spec': spec},
                      ),
                      bypassCloudflare: (String sourceId, Map<String, Object?> spec, CancellationToken _) => callHost(
                        'cloudflareBypass',
                        <String, Object?>{'sourceId': sourceId, 'spec': spec},
                        pauseDeadline: true,
                      ),
                    ),
              userAgent: userAgent,
              log: (String line) => toHost.send(<String, Object?>{'t': 'log', 'line': line}),
            );
            final Uint8List bytes = (raw['bytes']! as TransferableTypedData).materialize().asUint8List();
            final binding = ArtifactBinding.fromJson(
              Map<String, Object?>.from(raw['binding']! as Map<Object?, Object?>),
            );
            final settings = SettingsPayload.fromJson(
              Map<String, Object?>.from(raw['settings']! as Map<Object?, Object?>),
            );
            final List<PaperbackLoadedSource> sources = await h.load(
              bytes,
              binding,
              settings,
              apiFamily: raw['apiFamily'] as String?,
              cancel: cancel,
            );
            return <String, Object?>{
              'family': h.family.wire,
              'sources': <Object?>[
                for (final PaperbackLoadedSource s in sources)
                  <String, Object?>{
                    'sourceId': s.sourceId,
                    'name': s.name,
                    'language': s.language,
                    'version': s.version,
                  },
              ],
            };
          });
        case 'updateSettings':
          await runOp(id, (CancellationToken cancel) async {
            final settings = SettingsPayload.fromJson(
              Map<String, Object?>.from(raw['settings']! as Map<Object?, Object?>),
            );
            await host!.updateSettings(settings, cancel: cancel);
            return const <String, Object?>{};
          });
        case 'search':
          await runOp(id, (CancellationToken cancel) async {
            final PaperbackSearchPage page = await host!.withCancel(
              cancel,
              () => host!.search(
                raw['sourceId']! as String,
                raw['query']! as String,
                raw['cursor'] as String?,
                cancel: cancel,
              ),
            );
            return <String, Object?>{'items': page.items, 'nextCursor': page.nextCursor};
          });
        case 'details':
          await runOp(id, (CancellationToken cancel) async {
            return host!.withCancel(
              cancel,
              () => host!.details(raw['sourceId']! as String, raw['mangaId']! as String, cancel: cancel),
            );
          });
      }
    });
  });
}
