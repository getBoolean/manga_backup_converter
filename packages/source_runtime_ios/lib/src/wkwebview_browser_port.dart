// WKWebView implementation of the BrowserPort contract (KTD13, KTD20, U10).
//
// Backed by the Objective-C bridge in `src/webkit_bridge.m` bound via FFIgen in
// `runtime_bindings.g.dart`. Navigation, script-message, and sheet-dismissal
// delegates live in Objective-C and deliver events back to Dart via
// `NativeCallable.listener`; no platform channel is used.
import 'dart:async';
import 'dart:convert';
import 'dart:ffi' as ffi;
import 'dart:io' show Platform;
import 'dart:math';
import 'dart:ui' as ui;

import 'package:ffi/ffi.dart';
import 'package:flutter/widgets.dart' show AppLifecycleListener, AppLifecycleState;
import 'package:source_runtime/source_contracts.dart';
import 'package:source_runtime_ios/src/runtime_bindings.g.dart' as native;

/// Configuration of a [WKWebViewBrowserPort].
final class WKWebViewBrowserConfig {
  const WKWebViewBrowserConfig({
    this.allowInteraction = true,
    this.offlineAllowedHosts,
    this.inspectable = false,
    this.storageDeletionTimeout,
    this.onLog,
  });

  /// When false (unattended runs), [BrowserSession.showForInteraction]
  /// answers [BrowserInteractionRequired] without presenting anything.
  final bool allowInteraction;

  /// Replay mode for tests: when set, a WebKit content rule list blocks every
  /// http(s)/ws(s) load whose host is not listed, in every frame, so a test
  /// can never reach a server. Main-frame `loadData` content still renders
  /// (it is not a network load). `null` (production) blocks nothing.
  final Set<String>? offlineAllowedHosts;

  /// Makes session web views inspectable from Safari (debug builds only).
  final bool inspectable;

  /// How long [BrowserSession.close] waits for WebKit to confirm that the
  /// session's storage was deleted before reporting it unconfirmed; `null`
  /// waits for WebKit's completion handler.
  final Duration? storageDeletionTimeout;

  /// Receives diagnostic lines; pass a redacting sink (KTD9). Never receives
  /// cookie values, headers or page text.
  final void Function(String line)? onLog;
}

/// Shared native callback router for `src/webkit_bridge.m`.
abstract final class _WkBridge {
  static int _nextSessionId = 1;
  static int _nextOpId = 1;
  static bool _registered = false;

  static final Map<int, WeakReference<WKWebViewBrowserSession>> _sessions =
      <int, WeakReference<WKWebViewBrowserSession>>{};
  static final Map<int, void Function(int status, String? payload)> _ops =
      <int, void Function(int status, String? payload)>{};

  static late final ffi.NativeCallable<ffi.Void Function(ffi.Int64, ffi.Int32, ffi.Pointer<ffi.Char>)> _eventCb;
  static late final ffi.NativeCallable<ffi.Void Function(ffi.Int64, ffi.Int32, ffi.Pointer<ffi.Char>)> _opCb;

  static void ensureCallbacks() {
    if (_registered) return;
    _registered = true;
    _eventCb = ffi.NativeCallable<ffi.Void Function(ffi.Int64, ffi.Int32, ffi.Pointer<ffi.Char>)>.listener(_onEvent)
      ..keepIsolateAlive = false;
    _opCb = ffi.NativeCallable<ffi.Void Function(ffi.Int64, ffi.Int32, ffi.Pointer<ffi.Char>)>.listener(_onOp)
      ..keepIsolateAlive = false;
    native.srt_wk_set_callbacks(_eventCb.nativeFunction, _opCb.nativeFunction);
  }

  static int nextSessionId() => _nextSessionId++;

  static int registerOp(void Function(int status, String? payload) callback) {
    final int id = _nextOpId++;
    _ops[id] = callback;
    return id;
  }

  static void registerSession(int id, WKWebViewBrowserSession session) =>
      _sessions[id] = WeakReference<WKWebViewBrowserSession>(session);

  static void unregisterSession(int id) => _sessions.remove(id);

  static String? _consume(ffi.Pointer<ffi.Char> ptr) {
    if (ptr == ffi.nullptr) return null;
    try {
      return ptr.cast<Utf8>().toDartString();
    } finally {
      native.srt_free(ptr.cast());
    }
  }

  static void _onEvent(int sessionId, int kind, ffi.Pointer<ffi.Char> rawPayload) {
    final String? payload = _consume(rawPayload);
    _sessions[sessionId]?.target?._onNativeEvent(kind, payload);
  }

  static void _onOp(int opId, int status, ffi.Pointer<ffi.Char> rawPayload) {
    final String? payload = _consume(rawPayload);
    _ops.remove(opId)?.call(status, payload);
  }
}

T _withCString<T>(String? value, T Function(ffi.Pointer<ffi.Char> ptr) fn) {
  if (value == null) return fn(ffi.nullptr);
  final ffi.Pointer<Utf8> ptr = value.toNativeUtf8();
  try {
    return fn(ptr.cast<ffi.Char>());
  } finally {
    calloc.free(ptr);
  }
}

/// [BrowserPort] over WKWebView (KTD13).
///
/// - **Threading:** WebKit is main-thread only. Flutter 3.50 runs the root
///   isolate on the iOS platform thread, so this port must be created and
///   used on the root isolate; every WebKit call is dispatched through
///   `runOnPlatformThread`, which runs it on that thread. Listener callbacks
///   from WebKit arrive on the same isolate.
/// - **Storage:** every session gets its own non-persistent
///   `WKWebsiteDataStore`, so sources (and sessions) never share cookies or
///   web storage. [BrowserSession.close] deletes and verifies the store's
///   data. Nothing is ever written to a persistent store, so
///   [wipeAllSourceData] has nothing to delete.
/// - **Backgrounding (KTD12):** while the app is in the background
///   ([setBackgrounded], or [bindToAppLifecycle]) pending loads and
///   evaluations are cancelled, new ones are refused as cancelled, and late
///   callbacks are discarded; sessions stay open and are usable again in
///   the foreground. A visible interaction stays presented (the user may
///   switch apps to fetch a password) and keeps its own timeout.
final class WKWebViewBrowserPort implements BrowserPort {
  WKWebViewBrowserPort({this.config = const WKWebViewBrowserConfig()});

  final WKWebViewBrowserConfig config;

  /// Why this process cannot drive WKWebView, or `null` when it can.
  static String? get unavailableReason {
    if (!Platform.isIOS) return 'WKWebViewBrowserPort runs on iOS only';
    if (!ui.isRunningOnPlatformThread) {
      return 'WKWebViewBrowserPort must run on the root isolate on the iOS platform thread '
          '(Flutter merged platform and UI threads)';
    }
    return null;
  }

  final Set<WKWebViewBrowserSession> _sessions = <WKWebViewBrowserSession>{};
  int _validFrom = 0;
  int _nextId = 1;
  bool _backgrounded = false;
  bool _abandoned = false;
  Future<int?>? _offlineRuleId;
  int? _compiledRuleId;
  AppLifecycleListener? _lifecycle;

  /// Sessions currently open.
  Set<WKWebViewBrowserSession> get sessions => Set<WKWebViewBrowserSession>.unmodifiable(_sessions);

  bool get isBackgrounded => _backgrounded;

  void _log(String line) => config.onLog?.call('[wkwebview] $line');

  @override
  Future<BrowserOutcome<void>> wipeAllSourceData() async => const BrowserCompleted<void>(null);

  @override
  Future<BrowserOutcome<BrowserSession>> openSession(
    BrowserSessionRequest request, {
    CancellationToken? cancel,
  }) async {
    final String? unavailable = unavailableReason;
    if (unavailable != null) return BrowserCapabilityUnavailable<BrowserSession>('openSession', unavailable);
    if (_abandoned) return const BrowserCancelled<BrowserSession>('Browser port abandoned');
    if (request.generation < _validFrom) {
      return BrowserCancelled<BrowserSession>('Generation ${request.generation} is fenced');
    }
    if (cancel?.isCancelled ?? false) return BrowserCancelled<BrowserSession>(cancel!.reason ?? 'cancelled');
    if (_backgrounded) return const BrowserCancelled<BrowserSession>('The app is in the background');
    var ruleId = 0;
    if (config.offlineAllowedHosts != null) {
      final int? compiled = await (_offlineRuleId ??= _compileOfflineRules(config.offlineAllowedHosts!));
      if (compiled == null) {
        return const BrowserCapabilityUnavailable<BrowserSession>(
          'openSession',
          'The offline content rule list did not compile; refusing to open a session that could reach a server',
        );
      }
      ruleId = compiled;
    }
    final WKWebViewBrowserSession session = await ui.runOnPlatformThread(
      () => WKWebViewBrowserSession._(this, 'wk-${_nextId++}', request, ruleId),
    );
    // A session whose open completed after its generation was fenced closes
    // at once (protocol v1, "Late opens").
    if (request.generation < _validFrom || _abandoned || (cancel?.isCancelled ?? false)) {
      await session.close();
      return BrowserCancelled<BrowserSession>(
        cancel?.isCancelled ?? false ? (cancel!.reason ?? 'cancelled') : 'Generation fenced while opening',
      );
    }
    _sessions.add(session);
    return BrowserCompleted<BrowserSession>(session);
  }

  @override
  Future<void> fence(int generation) async {
    if (generation <= _validFrom) return;
    _validFrom = generation;
    final stale = <WKWebViewBrowserSession>[
      for (final WKWebViewBrowserSession s in _sessions)
        if (s.generation < generation) s,
    ];
    await Future.wait(<Future<void>>[
      for (final WKWebViewBrowserSession s in stale)
        s.close(reason: 'Generation ${s.generation} fenced').then((BrowserOutcome<void> closed) {
          if (closed is! BrowserCompleted<void>) _log('closing fenced session ${s.id} did not complete: $closed');
        }),
    ]);
  }

  /// Enters or leaves the background state (KTD12 iOS backgrounding).
  void setBackgrounded(bool backgrounded) {
    if (_backgrounded == backgrounded) return;
    _backgrounded = backgrounded;
    _log(backgrounded ? 'app entered the background' : 'app returned to the foreground');
    if (backgrounded) {
      for (final WKWebViewBrowserSession s in _sessions) {
        s._enterBackground();
      }
    }
  }

  /// Follows the Flutter app lifecycle: `hidden`/`paused` enter the
  /// background, `resumed` leaves it. Needs an initialized Flutter binding.
  void bindToAppLifecycle() {
    _lifecycle ??= AppLifecycleListener(
      onStateChange: (AppLifecycleState state) => switch (state) {
        AppLifecycleState.hidden || AppLifecycleState.paused => setBackgrounded(true),
        AppLifecycleState.resumed => setBackgrounded(false),
        AppLifecycleState.inactive || AppLifecycleState.detached => null,
      },
    );
  }

  /// Closes every session; later opens are refused.
  Future<void> dispose() async {
    _lifecycle?.dispose();
    _lifecycle = null;
    await fence(1 << 62);
    final int? ruleId = _compiledRuleId;
    _compiledRuleId = null;
    if (ruleId != null) {
      await ui.runOnPlatformThread(() => native.srt_wk_release_rules(ruleId));
    }
  }

  /// Test hook: drops every session without closing it or deleting storage,
  /// as a process death would. Later opens are refused.
  void debugAbandon() {
    _abandoned = true;
    for (final WKWebViewBrowserSession s in _sessions.toList()) {
      unawaited(s._teardown('Browser port abandoned', deleteStorage: false));
    }
    _sessions.clear();
  }

  Future<int?> _compileOfflineRules(Set<String> allowedHosts) {
    final completer = Completer<int?>();
    // WebKit's content-blocker regular expressions have no alternation, so
    // every scheme and host gets its own rule.
    const schemes = <String>['https?', 'wss?'];
    final String rules = jsonEncode(<Object?>[
      for (final String scheme in schemes)
        <String, Object?>{
          'trigger': <String, Object?>{'url-filter': '^$scheme://'},
          'action': <String, Object?>{'type': 'block'},
        },
      for (final String host in allowedHosts)
        for (final String scheme in schemes)
          <String, Object?>{
            'trigger': <String, Object?>{'url-filter': '^$scheme://${RegExp.escape(host)}[:/]'},
            'action': <String, Object?>{'type': 'ignore-previous-rules'},
          },
    ]);
    final identifier = 'srt-offline-${rules.hashCode.toUnsigned(32).toRadixString(16)}';
    unawaited(
      ui.runOnPlatformThread(() {
        _WkBridge.ensureCallbacks();
        late final int opId;
        opId = _WkBridge.registerOp((int status, String? error) {
          if (status == 1) {
            _compiledRuleId = opId;
            completer.complete(opId);
          } else {
            _log('offline rule list failed to compile: ${error ?? '?'}');
            completer.complete(null);
          }
        });
        _withCString(
          identifier,
          (ffi.Pointer<ffi.Char> idPtr) => _withCString(
            rules,
            (ffi.Pointer<ffi.Char> rulesPtr) => native.srt_wk_compile_rules(opId, idPtr, rulesPtr),
          ),
        );
      }),
    );
    return completer.future;
  }
}

/// One settle-once pending operation of a session.
final class _Op<T> {
  _Op(this.operation);

  final String operation;
  final Completer<BrowserOutcome<T>> _completer = Completer<BrowserOutcome<T>>();
  StreamSubscription<void>? _cancelSub;

  Future<BrowserOutcome<T>> get future => _completer.future;

  bool get isSettled => _completer.isCompleted;

  bool settle(BrowserOutcome<T> outcome) {
    if (_completer.isCompleted) return false;
    _completer.complete(outcome);
    unawaited(_cancelSub?.cancel());
    return true;
  }

  void cancel(String reason) => settle(BrowserCancelled<T>(reason));
}

/// A pending main-frame navigation.
final class _Nav {
  _Nav(this.op, this.requested);

  final _Op<BrowserPage> op;
  final Uri requested;

  /// Address of the `WKNavigation` WebKit returned for this load.
  int navigation = 0;
}

/// A WKWebView session; see [WKWebViewBrowserPort].
final class WKWebViewBrowserSession implements BrowserSession {
  WKWebViewBrowserSession._(this._port, this.id, BrowserSessionRequest request, int ruleId)
    : source = request.source,
      generation = request.generation,
      _nativeId = _WkBridge.nextSessionId(),
      _bridgeName = 'srt${_randomHex()}' {
    _WkBridge.ensureCallbacks();
    _WkBridge.registerSession(_nativeId, this);
    final int parked = _withCString(
      request.userAgent,
      (ffi.Pointer<ffi.Char> uaPtr) => _withCString(
        _bridgeName,
        (ffi.Pointer<ffi.Char> bridgePtr) => native.srt_wk_create(
          _nativeId,
          uaPtr,
          _port.config.inspectable ? 1 : 0,
          ruleId,
          bridgePtr,
        ),
      ),
    );
    if (parked == 0) {
      _port._log('no foreground window: session $id runs outside the view hierarchy (throttled)');
    }
  }

  static final Random _random = Random.secure();

  static String _randomHex() =>
      List<String>.generate(8, (_) => _random.nextInt(256).toRadixString(16).padLeft(2, '0')).join();

  final WKWebViewBrowserPort _port;
  final int _nativeId;

  @override
  final String id;

  @override
  final SourceIdentity source;

  @override
  final int generation;

  /// Private script-message handler name behind every channel object.
  final String _bridgeName;

  String? _closedReason;
  Future<BrowserOutcome<void>>? _closeFuture;
  Uri? _documentUrl;
  _Nav? _nav;
  final Set<_Op<Object?>> _pending = <_Op<Object?>>{};
  final Map<String, void Function(String message)> _channels = <String, void Function(String message)>{};
  _Op<void>? _interactionOp;

  bool get isClosed => _closedReason != null;

  /// The session's top-level document URL as the origin rule sees it.
  Uri? get documentUrl => _documentUrl;

  /// Operations still waiting for WebKit (for disposal tests).
  int get pendingOperations => _pending.where((_Op<Object?> o) => !o.isSettled).length + (_nav == null ? 0 : 1);

  bool get _fenced => generation < _port._validFrom;

  bool get _ignoreCallbacks => isClosed || _fenced;

  BrowserCancelled<T>? _dead<T>(CancellationToken? cancel) {
    final String? closed = _closedReason;
    if (closed != null) return BrowserCancelled<T>(closed);
    if (_fenced) return BrowserCancelled<T>('Generation $generation is fenced');
    if (cancel?.isCancelled ?? false) return BrowserCancelled<T>(cancel!.reason ?? 'cancelled');
    return null;
  }

  BrowserCancelled<T>? _refuseWork<T>(CancellationToken? cancel) =>
      _dead<T>(cancel) ?? (_port._backgrounded ? BrowserCancelled<T>('The app is in the background') : null);

  _Op<T> _track<T>(String operation, CancellationToken? cancel) {
    final op = _Op<T>(operation);
    _pending.add(op as _Op<Object?>);
    unawaited(op.future.whenComplete(() => _pending.remove(op)));
    if (cancel != null) {
      op._cancelSub = cancel.whenCancelled.asStream().listen((_) => op.cancel(cancel.reason ?? 'cancelled'));
    }
    return op;
  }

  // --- native events ---------------------------------------------------------

  void _onNativeEvent(int kind, String? payload) {
    if (_ignoreCallbacks) return;
    switch (kind) {
      case native.SRT_WK_EVENT_COMMIT:
        final Map<String, Object?>? d = _decodeMap(payload);
        final Object? url = d?['url'];
        _documentUrl = url is String ? Uri.tryParse(url) : null;
      case native.SRT_WK_EVENT_FINISH:
        final Map<String, Object?>? d = _decodeMap(payload);
        final Object? urlStr = d?['url'];
        final Uri? finalUrl = urlStr is String ? Uri.tryParse(urlStr) : null;
        _documentUrl = finalUrl;
        final _Nav? nav = _nav;
        final int navPtr = (d?['nav'] as num?)?.toInt() ?? 0;
        if (nav == null || !_isCurrentNav(nav, navPtr)) return;
        if (finalUrl != null && !BrowserUrlPolicy.isNavigable(finalUrl)) {
          nav.op.settle(
            BrowserCapabilityUnavailable<BrowserPage>(nav.op.operation, 'Ended on scheme "${finalUrl.scheme}"'),
          );
          return;
        }
        final int? statusCode = (d?['status'] as num?)?.toInt();
        nav.op.settle(
          BrowserCompleted<BrowserPage>(BrowserPage(finalUrl: finalUrl ?? nav.requested, statusCode: statusCode)),
        );
      case native.SRT_WK_EVENT_FAIL:
        final Map<String, Object?>? d = _decodeMap(payload);
        final _Nav? nav = _nav;
        final int navPtr = (d?['nav'] as num?)?.toInt() ?? 0;
        if (nav == null || !_isCurrentNav(nav, navPtr)) return;
        final Object? failing = d?['url'];
        final Uri? failingUrl = failing is String ? Uri.tryParse(failing) : null;
        if (failingUrl != null && !BrowserUrlPolicy.isNavigable(failingUrl)) {
          nav.op.settle(
            BrowserCapabilityUnavailable<BrowserPage>(
              nav.op.operation,
              'Navigation to scheme "${failingUrl.scheme}" is not allowed (only http, https, about:blank)',
            ),
          );
          return;
        }
        final String domain = d?['domain'] as String? ?? '';
        final int code = (d?['code'] as num?)?.toInt() ?? 0;
        // NSURLErrorNoPermissionsToReadFile: WebKit's network layer refused a
        // local-file target (a redirect to file:), before any delegate saw it.
        if (domain == 'NSURLErrorDomain' && code == -1102) {
          nav.op.settle(
            BrowserCapabilityUnavailable<BrowserPage>(
              nav.op.operation,
              'WebKit refused a local-resource target (redirect to file:); only http, https and about:blank are allowed',
            ),
          );
          return;
        }
        final String message = d?['message'] as String? ?? 'Navigation failed';
        nav.op.settle(BrowserNavigationFailed<BrowserPage>(failingUrl ?? nav.requested, '$message ($domain $code)'));
      case native.SRT_WK_EVENT_SCHEME_REFUSED:
        final Map<String, Object?>? d = _decodeMap(payload);
        final mainFrame = d?['main'] == true;
        final String scheme = d?['scheme'] as String? ?? '';
        _port._log('refused a ${mainFrame ? 'main-frame' : 'child-frame'} navigation to scheme "$scheme"');
        if (mainFrame) {
          _nav?.op.settle(
            BrowserCapabilityUnavailable<BrowserPage>(
              _nav!.op.operation,
              'Navigation to scheme "$scheme" is not allowed (only http, https, about:blank)',
            ),
          );
        }
      case native.SRT_WK_EVENT_TERMINATED:
        _port._log('web content process of session $id terminated');
        _nav?.op.settle(BrowserNavigationFailed<BrowserPage>(_nav!.requested, 'The web content process terminated'));
        for (final _Op<Object?> op in _pending.toList()) {
          op.cancel('The web content process terminated');
        }
      case native.SRT_WK_EVENT_MESSAGE:
        final Map<String, Object?>? d = _decodeMap(payload);
        if (d == null) return;
        final Object? channel = d['c'];
        final Object? text = d['m'];
        if (channel is! String || text is! String) return;
        final void Function(String)? handler = _channels[channel];
        if (handler == null) return;
        final Uri? document = _documentUrl;
        final String scheme = d['scheme'] as String? ?? '';
        final String host = d['host'] as String? ?? '';
        final int port = (d['port'] as num?)?.toInt() ?? 0;
        if (document == null || scheme.isEmpty || host.isEmpty) return;
        final frameOrigin = Uri(scheme: scheme, host: host, port: port == 0 ? null : port);
        if (!BrowserMessageChannel.accepts(documentUrl: document, frameOrigin: frameOrigin)) return;
        try {
          handler(text);
        } on Object catch (e) {
          _port._log('message handler for channel "$channel" threw: $e');
        }
      case native.SRT_WK_EVENT_DISMISSED:
        _interactionOp?.settle(const BrowserCompleted<void>(null));
    }
  }

  static Map<String, Object?>? _decodeMap(String? payload) {
    if (payload == null || payload.isEmpty) return null;
    try {
      final Object? decoded = jsonDecode(payload);
      return decoded is Map<String, Object?> ? decoded : null;
    } on FormatException {
      return null;
    }
  }

  bool _isCurrentNav(_Nav nav, int navPtr) => nav.navigation == 0 || nav.navigation == navPtr;

  // --- loads -----------------------------------------------------------------

  @override
  Future<BrowserOutcome<BrowserPage>> loadUrl(
    Uri url, {
    Map<String, String> headers = const <String, String>{},
    CancellationToken? cancel,
  }) async {
    final BrowserCancelled<BrowserPage>? refused = _refuseWork<BrowserPage>(cancel);
    if (refused != null) return refused;
    final BrowserCapabilityUnavailable<BrowserPage>? scheme = BrowserUrlPolicy.checkNavigation<BrowserPage>(
      url,
      'loadUrl',
    );
    if (scheme != null) return scheme;
    final _Nav nav = _beginNav(url, cancel, isData: false);
    await ui.runOnPlatformThread(() {
      if (nav.op.isSettled || isClosed) return;
      final int res = _withCString(
        url.toString(),
        (ffi.Pointer<ffi.Char> u) => _withCString(
          headers.isEmpty ? null : jsonEncode(headers),
          (ffi.Pointer<ffi.Char> h) => native.srt_wk_load_url(_nativeId, u, h),
        ),
      );
      if (res == -1) {
        nav.op.settle(BrowserNavigationFailed<BrowserPage>(url, 'WebKit rejected the URL'));
      } else {
        nav.navigation = res;
      }
    });
    return nav.op.future;
  }

  @override
  Future<BrowserOutcome<BrowserPage>> loadData(String html, {required Uri baseUrl, CancellationToken? cancel}) async {
    final BrowserCancelled<BrowserPage>? refused = _refuseWork<BrowserPage>(cancel);
    if (refused != null) return refused;
    final BrowserCapabilityUnavailable<BrowserPage>? base = BrowserUrlPolicy.checkBaseUrl<BrowserPage>(
      baseUrl,
      'loadData',
    );
    if (base != null) return base;
    final _Nav nav = _beginNav(baseUrl, cancel, isData: true);
    await ui.runOnPlatformThread(() {
      if (nav.op.isSettled || isClosed) return;
      final int res = _withCString(
        html,
        (ffi.Pointer<ffi.Char> h) => _withCString(
          baseUrl.toString(),
          (ffi.Pointer<ffi.Char> b) => native.srt_wk_load_data(_nativeId, h, b),
        ),
      );
      if (res == -1) {
        nav.op.settle(BrowserNavigationFailed<BrowserPage>(baseUrl, 'WebKit rejected the base URL'));
      } else {
        nav.navigation = res;
      }
    });
    return nav.op.future;
  }

  _Nav _beginNav(Uri url, CancellationToken? cancel, {required bool isData}) {
    _nav?.op.cancel('Superseded by a new load');
    final _Op<BrowserPage> op = _track<BrowserPage>(isData ? 'loadData' : 'loadUrl', cancel);
    final _Nav nav = _nav = _Nav(op, url);
    unawaited(
      op.future.whenComplete(() {
        if (identical(_nav, nav)) _nav = null;
      }),
    );
    return nav;
  }

  // --- scripts and channels ------------------------------------------------

  static const String _evaluateBody = '''
var v;
try { v = (0, eval)(s); v = await v; }
catch (e) {
  var m;
  try { m = (e !== null && typeof e === 'object' && 'message' in e) ? String(e.name) + ': ' + String(e.message) : String(e); }
  catch (x) { m = 'The script threw a value that cannot be converted to a string'; }
  return JSON.stringify({e: m});
}
var j;
try { j = JSON.stringify(v); } catch (x) { j = undefined; }
return JSON.stringify({ok: j === undefined ? 'null' : j});
''';

  @override
  Future<BrowserOutcome<String>> evaluate(String script, {CancellationToken? cancel}) async {
    final BrowserCancelled<String>? refused = _refuseWork<String>(cancel);
    if (refused != null) return refused;
    final _Op<String> op = _track<String>('evaluate', cancel);
    await ui.runOnPlatformThread(() {
      if (op.isSettled || isClosed) return;
      final int opId = _WkBridge.registerOp((int status, String? payload) => op.settle(_evaluated(status, payload)));
      _withCString(
        _evaluateBody,
        (ffi.Pointer<ffi.Char> b) => _withCString(
          script,
          (ffi.Pointer<ffi.Char> s) => native.srt_wk_evaluate(_nativeId, opId, b, s),
        ),
      );
    });
    return op.future;
  }

  BrowserOutcome<String> _evaluated(int status, String? payload) {
    if (_ignoreCallbacks) return BrowserCancelled<String>(_closedReason ?? 'Generation $generation is fenced');
    if (status == 1 && payload != null) {
      try {
        final wire = jsonDecode(payload) as Map<String, Object?>;
        final Object? thrown = wire['e'];
        if (thrown is String) return BrowserScriptError<String>(thrown);
        return BrowserCompleted<String>(wire['ok'] as String? ?? 'null');
      } on FormatException catch (e) {
        return BrowserScriptError<String>('Unreadable evaluation result: ${e.message}');
      }
    }
    if (status == 2) return BrowserScriptError<String>(payload ?? 'Script error');
    if (status == 3) return BrowserCancelled<String>('Evaluation ended: ${payload ?? 'cancelled'}');
    return const BrowserCompleted<String>('null');
  }

  /// Fire-and-forget script in the current main frame (channel updates).
  Future<void> _runInCurrentDocument(String script) {
    final completer = Completer<void>();
    unawaited(
      ui.runOnPlatformThread(() {
        if (isClosed) {
          completer.complete();
          return;
        }
        final int opId = _WkBridge.registerOp((_, _) => completer.complete());
        _withCString(script, (ffi.Pointer<ffi.Char> s) => native.srt_wk_evaluate(_nativeId, opId, s, ffi.nullptr));
      }),
    );
    return completer.future;
  }

  String _channelScript(Iterable<String> names) =>
      '''
(function () {
  var mh = window.webkit && window.webkit.messageHandlers;
  var h = mh && mh[${jsonEncode(_bridgeName)}];
  if (!h) return;
  ${jsonEncode(names.toList())}.forEach(function (n) {
    try {
      window[n] = Object.freeze({
        postMessage: function (m) { if (typeof m === 'string') h.postMessage({c: n, m: m}); }
      });
    } catch (e) {}
  });
})();
void 0;
''';

  /// Rebuilds the document-start user scripts for registered message channels.
  Future<void> _rebuildUserScripts() => ui.runOnPlatformThread(() {
    if (isClosed) return;
    _withCString(
      _channels.isEmpty ? null : _channelScript(_channels.keys),
      (ffi.Pointer<ffi.Char> s) => native.srt_wk_set_user_script(_nativeId, s),
    );
  });

  @override
  Future<BrowserOutcome<void>> setMessageHandler(String name, void Function(String message)? handler) async {
    final BrowserCancelled<void>? dead = _dead<void>(null);
    if (dead != null) return dead;
    final BrowserCapabilityUnavailable<void>? invalid = BrowserMessageChannel.checkName<void>(name);
    if (invalid != null) return invalid;
    final bool existed = _channels.containsKey(name);
    if (handler == null) {
      if (!existed) return const BrowserCompleted<void>(null);
      _channels.remove(name);
      await _rebuildUserScripts();
      await _runInCurrentDocument('try { delete window[${jsonEncode(name)}]; } catch (e) {} void 0;');
    } else {
      _channels[name] = handler;
      if (!existed) {
        await _rebuildUserScripts();
        await _runInCurrentDocument(_channelScript(<String>[name]));
      }
    }
    return const BrowserCompleted<void>(null);
  }

  // --- cookies and user agent -----------------------------------------------

  @override
  Future<BrowserOutcome<List<BrowserCookie>>> getCookies(Uri url, {CancellationToken? cancel}) async {
    final BrowserCancelled<List<BrowserCookie>>? dead = _dead<List<BrowserCookie>>(cancel);
    if (dead != null) return dead;
    final _Op<List<BrowserCookie>> op = _track<List<BrowserCookie>>('getCookies', cancel);
    await ui.runOnPlatformThread(() {
      if (op.isSettled || isClosed) return;
      final int opId = _WkBridge.registerOp((int status, String? payload) {
        if (_ignoreCallbacks) {
          op.cancel(_closedReason ?? 'Generation $generation is fenced');
          return;
        }
        final cookies = <BrowserCookie>[];
        if (status == 1 && payload != null) {
          final list = jsonDecode(payload) as List<Object?>;
          for (final raw in list) {
            final c = raw! as Map<String, Object?>;
            final domain = c['domain']! as String;
            final path = c['path']! as String;
            final secure = c['secure'] == true;
            if (!_cookieMatches(url, domain: domain, path: path, secure: secure)) continue;
            final int? expiresMs = (c['expiresMs'] as num?)?.toInt();
            cookies.add(
              BrowserCookie(
                name: c['name']! as String,
                value: c['value']! as String,
                domain: domain,
                path: path,
                expires: expiresMs == null ? null : DateTime.fromMillisecondsSinceEpoch(expiresMs, isUtc: true),
                secure: secure,
                httpOnly: c['httpOnly'] == true,
              ),
            );
          }
        }
        op.settle(BrowserCompleted<List<BrowserCookie>>(cookies));
      });
      native.srt_wk_get_cookies(_nativeId, opId);
    });
    return op.future;
  }

  static bool _cookieMatches(Uri url, {required String domain, required String path, required bool secure}) {
    if (secure && url.scheme != 'https') return false;
    final String host = url.host.toLowerCase();
    final String d = domain.toLowerCase();
    final bool domainOk = d.startsWith('.') ? (host == d.substring(1) || host.endsWith(d)) : host == d;
    if (!domainOk) return false;
    final String requestPath = url.path.isEmpty ? '/' : url.path;
    if (path.isEmpty || path == '/') return true;
    return requestPath == path || requestPath.startsWith(path.endsWith('/') ? path : '$path/');
  }

  @override
  Future<BrowserOutcome<void>> setCookie(Uri url, BrowserCookie cookie, {CancellationToken? cancel}) async {
    final BrowserCancelled<void>? dead = _dead<void>(cancel);
    if (dead != null) return dead;
    if (!BrowserUrlPolicy.isAllowedBaseUrl(url)) {
      return BrowserCapabilityUnavailable<void>('setCookie', 'Cookie URL scheme "${url.scheme}" is not http(s)');
    }
    final String payload = jsonEncode(<String, Object?>{
      'name': cookie.name,
      'value': cookie.value,
      'domain': cookie.domain ?? url.host,
      'path': cookie.path ?? '/',
      'secure': cookie.secure,
      'httpOnly': cookie.httpOnly,
      if (cookie.expires != null) 'expiresMs': cookie.expires!.toUtc().millisecondsSinceEpoch,
    });
    final _Op<void> op = _track<void>('setCookie', cancel);
    await ui.runOnPlatformThread(() {
      if (op.isSettled || isClosed) return;
      final int opId = _WkBridge.registerOp((int status, _) {
        if (_ignoreCallbacks) {
          op.cancel(_closedReason ?? 'Generation $generation is fenced');
          return;
        }
        if (status == 0) {
          op.settle(const BrowserCapabilityUnavailable<void>('setCookie', 'WebKit rejected the cookie properties'));
        } else {
          op.settle(const BrowserCompleted<void>(null));
        }
      });
      _withCString(payload, (ffi.Pointer<ffi.Char> p) => native.srt_wk_set_cookie(_nativeId, opId, p));
    });
    return op.future;
  }

  @override
  Future<BrowserOutcome<void>> setUserAgent(String userAgent, {CancellationToken? cancel}) async {
    final BrowserCancelled<void>? dead = _dead<void>(cancel);
    if (dead != null) return dead;
    await ui.runOnPlatformThread(() {
      if (isClosed) return;
      _withCString(userAgent, (ffi.Pointer<ffi.Char> ua) => native.srt_wk_set_user_agent(_nativeId, ua));
    });
    return const BrowserCompleted<void>(null);
  }

  /// The user agent WebKit will send (custom or default), for tests.
  Future<String?> debugUserAgent() async {
    final BrowserOutcome<String> ua = await evaluate('navigator.userAgent');
    final String? json = ua.valueOrNull;
    return json == null ? null : jsonDecode(json) as String?;
  }

  // --- interaction -------------------------------------------------------

  @override
  Future<BrowserOutcome<void>> showForInteraction({required Duration timeout, CancellationToken? cancel}) async {
    final BrowserCancelled<void>? dead = _dead<void>(cancel);
    if (dead != null) return dead;
    if (!_port.config.allowInteraction) {
      return const BrowserInteractionRequired<void>('Visible browser interaction is disabled for this run');
    }
    if (_port._backgrounded) return const BrowserInteractionRequired<void>('The app is in the background');
    if (_interactionOp != null && !_interactionOp!.isSettled) {
      return const BrowserCapabilityUnavailable<void>('showForInteraction', 'An interaction is already showing');
    }
    final _Op<void> op = _track<void>('showForInteraction', cancel);
    _interactionOp = op;
    final int presented = await ui.runOnPlatformThread(() => isClosed ? 0 : native.srt_wk_present(_nativeId));
    if (presented == 0) {
      op.settle(
        const BrowserInteractionRequired<void>('No foreground window is available to present the browser in'),
      );
      return op.future;
    }
    final timer = Timer(timeout, () {
      if (op.settle(BrowserInteractionRequired<void>('Interaction timed out after $timeout'))) {
        unawaited(ui.runOnPlatformThread(() => native.srt_wk_dismiss(_nativeId)));
      }
    });
    unawaited(
      op.future.whenComplete(() {
        timer.cancel();
        unawaited(ui.runOnPlatformThread(() => native.srt_wk_dismiss(_nativeId)));
      }),
    );
    return op.future;
  }

  /// Whether an interaction is presented now.
  bool get isShowingInteraction => _interactionOp != null && !_interactionOp!.isSettled;

  /// Test hook: dismisses a shown interaction exactly as the user swiping
  /// the sheet away does (UIKit sends no dismissal callback for a
  /// programmatic dismissal, so this settles the same operation).
  Future<void> debugUserDismiss() async {
    final _Op<void>? op = _interactionOp;
    if (op == null) return;
    await ui.runOnPlatformThread(() => native.srt_wk_dismiss(_nativeId));
    op.settle(const BrowserCompleted<void>(null));
  }

  // --- lifetime ---------------------------------------------------------

  void _enterBackground() {
    if (isClosed) return;
    final _Nav? nav = _nav;
    if (nav != null) {
      nav.op.cancel('The app entered the background');
      unawaited(ui.runOnPlatformThread(() => native.srt_wk_stop(_nativeId)));
    }
    for (final _Op<Object?> op in _pending.toList()) {
      if (op.operation == 'showForInteraction') continue;
      op.cancel('The app entered the background');
    }
  }

  @override
  Future<BrowserOutcome<void>> close({String reason = 'Session closed'}) =>
      _closeFuture ??= _teardown(reason, deleteStorage: true);

  Future<BrowserOutcome<void>> _teardown(String reason, {required bool deleteStorage}) async {
    _closedReason ??= reason;
    _port._sessions.remove(this);
    _WkBridge.unregisterSession(_nativeId);
    _channels.clear();
    _nav?.op.cancel(reason);
    for (final _Op<Object?> op in _pending.toList()) {
      op.cancel(reason);
    }
    if (!deleteStorage) {
      await ui.runOnPlatformThread(() => native.srt_wk_close(_nativeId, 0, 0));
      return const BrowserCompleted<void>(null);
    }
    final completer = Completer<(int, int)>();
    await ui.runOnPlatformThread(() {
      final int opId = _WkBridge.registerOp((_, String? payload) {
        final Map<String, Object?>? d = _decodeMap(payload);
        completer.complete(((d?['records'] as num?)?.toInt() ?? 0, (d?['cookies'] as num?)?.toInt() ?? 0));
      });
      native.srt_wk_close(_nativeId, opId, 1);
    });
    Future<(int, int)> confirmed = completer.future;
    final Duration? bound = _port.config.storageDeletionTimeout;
    if (bound != null) confirmed = confirmed.timeout(bound);
    try {
      final (int leftRecords, int leftCookies) = await confirmed;
      if (leftRecords == 0 && leftCookies == 0) return const BrowserCompleted<void>(null);
      return BrowserCapabilityUnavailable<void>(
        'close',
        'Storage deletion left $leftRecords data records and $leftCookies cookies',
      );
    } on TimeoutException {
      return BrowserCapabilityUnavailable<void>('close', 'WebKit did not confirm storage deletion within $bound');
    }
  }

  @override
  String toString() => 'WKWebViewBrowserSession($id, ${source.sourceId}, generation $generation)';
}
