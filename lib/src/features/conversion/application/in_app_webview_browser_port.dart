import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show defaultTargetPlatform;
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:mangabackupconverter/src/routing/router/router.dart'
    show rootNavigatorKey;
import 'package:source_runtime/source_contracts.dart';

/// Configuration of [InAppWebViewBrowserPort].
@immutable
final class InAppWebViewBrowserConfig {
  const InAppWebViewBrowserConfig({
    this.allowInteraction = true,
    this.navigatorKey,
    this.offlineAllowedHosts,
    this.inspectable = false,
    this.onLog,
  });

  /// Whether [BrowserSession.showForInteraction] may present the WebView to
  /// the user. `false` for unattended runs.
  final bool allowInteraction;

  /// Root navigator key whose [Overlay] hosts visible interaction views.
  /// Defaults to [rootNavigatorKey].
  final GlobalKey<NavigatorState>? navigatorKey;

  /// Replay/test mode: when non-null, only requests to these hosts are
  /// permitted; all other http(s) requests are blocked.
  final Set<String>? offlineAllowedHosts;

  /// Enables remote WebView inspection in debug builds.
  final bool inspectable;

  /// Diagnostic sink (redacted by the composition root).
  final void Function(String line)? onLog;
}

/// Shared Flutter [BrowserPort] backed by `flutter_inappwebview` (OS-builtin
/// WebView on Android and WKWebView on iOS, no external browser required).
///
/// Sessions prefer hosting their `InAppWebView` inside the root [Overlay]
/// (parked offscreen while hidden and expanded to a modal scaffold during
/// [BrowserSession.showForInteraction]) so the native WebView and its DOM,
/// cookies and JS state survive show/hide transitions without disposal. When
/// no Flutter [Overlay] is mounted (headless tests), sessions fall back to
/// [HeadlessInAppWebView].
final class InAppWebViewBrowserPort implements BrowserPort {
  InAppWebViewBrowserPort({this.config = const InAppWebViewBrowserConfig()});

  final InAppWebViewBrowserConfig config;

  final Set<InAppWebViewBrowserSession> _sessions =
      <InAppWebViewBrowserSession>{};
  SourceIdentity? _activeStorageSource;
  int _nextSession = 1;
  int _validFrom = 0;
  bool _backgrounded = false;
  bool _disposed = false;
  _LifecycleObserver? _observer;

  /// Currently open sessions (for resource-leak checks in tests).
  Set<InAppWebViewBrowserSession> get sessions =>
      Set<InAppWebViewBrowserSession>.unmodifiable(_sessions);

  /// Whether the app is currently backgrounded.
  bool get isBackgrounded => _backgrounded;

  /// Cancels pending operations while backgrounded and refuses new ones until
  /// the app returns to the foreground (KTD12/KTD18).
  void setBackgrounded(bool backgrounded) {
    if (_backgrounded == backgrounded) return;
    _backgrounded = backgrounded;
    if (backgrounded) {
      for (final InAppWebViewBrowserSession s in _sessions.toList()) {
        s._cancelAll('app-backgrounded');
      }
    }
  }

  /// Subscribes to [WidgetsBinding] app-lifecycle transitions.
  void bindToAppLifecycle() {
    if (_observer != null || _disposed) return;
    final observer = _LifecycleObserver(this);
    _observer = observer;
    WidgetsBinding.instance.addObserver(observer);
  }

  GlobalKey<NavigatorState> get _navKey =>
      config.navigatorKey ?? rootNavigatorKey;

  void _log(String message) => config.onLog?.call('[mobile_webview] $message');

  Future<void> _ensureStorageOwner(SourceIdentity source) async {
    if (_activeStorageSource == source) return;
    if (_activeStorageSource != null) {
      await CookieManager.instance().deleteAllCookies();
      await _wipeWebStorage();
    }
    _activeStorageSource = source;
  }

  @override
  Future<BrowserOutcome<void>> wipeAllSourceData() async {
    if (_disposed) {
      return const BrowserCancelled<void>('Browser port disposed');
    }
    try {
      await CookieManager.instance().deleteAllCookies();
      await _wipeWebStorage();
      if (defaultTargetPlatform == TargetPlatform.android) {
        await InAppWebViewController.clearAllCache();
      }
      _activeStorageSource = null;
      return const BrowserCompleted<void>(null);
    } on Object catch (e) {
      return BrowserCapabilityUnavailable<void>(
        'wipeAllSourceData',
        'Failed to wipe WebView data: $e',
      );
    }
  }

  @override
  Future<BrowserOutcome<BrowserSession>> openSession(
    BrowserSessionRequest request, {
    CancellationToken? cancel,
  }) async {
    final BrowserCancelled<BrowserSession>? dead = _checkAlive<BrowserSession>(
      request.generation,
      cancel,
    );
    if (dead != null) return dead;
    await _ensureStorageOwner(request.source);
    final sessionId = 'wv-${_nextSession++}';
    final session = InAppWebViewBrowserSession._(
      this,
      sessionId,
      request.source,
      request.generation,
      initialUserAgent: request.userAgent,
    );
    _sessions.add(session);
    final BrowserOutcome<void> started = await session._start(cancel);
    if (started is! BrowserCompleted<void>) {
      _sessions.remove(session);
      await session.close();
      return switch (started) {
        BrowserCancelled<void>(:final String reason) =>
          BrowserCancelled<BrowserSession>(reason),
        BrowserCapabilityUnavailable<void>(
          :final String operation,
          :final String reason,
        ) =>
          BrowserCapabilityUnavailable<BrowserSession>(operation, reason),
        BrowserNavigationFailed<void>(:final Uri url, :final String reason) =>
          BrowserNavigationFailed<BrowserSession>(url, reason),
        BrowserInteractionRequired<void>(:final String reason) =>
          BrowserInteractionRequired<BrowserSession>(reason),
        BrowserScriptError<void>(:final String message) =>
          BrowserScriptError<BrowserSession>(message),
        BrowserCompleted<void>() => throw StateError('unreachable'),
      };
    }
    final BrowserCancelled<BrowserSession>? postDead =
        _checkAlive<BrowserSession>(request.generation, cancel);
    if (postDead != null) {
      await session.close();
      return postDead;
    }
    return BrowserCompleted<BrowserSession>(session);
  }

  @override
  Future<void> fence(int validFrom) async {
    if (validFrom > _validFrom) _validFrom = validFrom;
    final List<InAppWebViewBrowserSession> stale = _sessions
        .where((InAppWebViewBrowserSession s) => s.generation < _validFrom)
        .toList();
    for (final s in stale) {
      await s._closeInternal('Generation ${s.generation} is fenced');
    }
  }

  /// Drops all sessions immediately (test hook simulating process abandonment).
  @visibleForTesting
  Future<void> debugAbandon() async {
    for (final InAppWebViewBrowserSession s in _sessions.toList()) {
      await s._closeInternal('Browser port abandoned');
    }
  }

  /// Closes every session and detaches any lifecycle observer.
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    final _LifecycleObserver? observer = _observer;
    if (observer != null) {
      _observer = null;
      WidgetsBinding.instance.removeObserver(observer);
    }
    for (final InAppWebViewBrowserSession s in _sessions.toList()) {
      await s._closeInternal('Browser port disposed');
    }
  }

  BrowserCancelled<T>? _checkAlive<T>(
    int generation,
    CancellationToken? cancel,
  ) {
    if (_disposed) return BrowserCancelled<T>('Browser port disposed');
    if (_backgrounded) return BrowserCancelled<T>('app-backgrounded');
    return BrowserOpTracker.checkAlive<T>(
      closedReason: null,
      generation: generation,
      validFrom: _validFrom,
      cancel: cancel,
    );
  }
}

final class _LifecycleObserver with WidgetsBindingObserver {
  _LifecycleObserver(this._port);

  final InAppWebViewBrowserPort _port;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.resumed:
        _port.setBackgrounded(false);
      case AppLifecycleState.hidden:
      case AppLifecycleState.paused:
      case AppLifecycleState.detached:
        _port.setBackgrounded(true);
      case AppLifecycleState.inactive:
        break;
    }
  }
}

/// One WebView session hosted by [InAppWebViewBrowserPort].
final class InAppWebViewBrowserSession implements BrowserSession {
  InAppWebViewBrowserSession._(
    this._port,
    this.id,
    this.source,
    this.generation, {
    this.initialUserAgent,
  });

  final InAppWebViewBrowserPort _port;
  final String? initialUserAgent;

  @override
  final String id;

  @override
  final SourceIdentity source;

  @override
  final int generation;

  final BrowserOpTracker _ops = BrowserOpTracker();
  final BrowserChannelRegistry _channels = BrowserChannelRegistry();
  final String _bridgeName = BrowserMessageChannel.randomBridgeName();
  final Completer<InAppWebViewController> _ready =
      Completer<InAppWebViewController>();
  final ValueNotifier<bool> _visible = ValueNotifier<bool>(false);

  OverlayEntry? _overlayEntry;
  HeadlessInAppWebView? _headless;
  InAppWebViewController? _controller;
  _PendingNav? _nav;
  BrowserPendingOp<void>? _interaction;
  Uri? _topUrl;
  String? _closedReason;

  bool get isClosed => _closedReason != null;

  /// In-flight operations tracked on this session.
  int get pendingOperations => _ops.pendingCount;

  /// Whether [showForInteraction] is currently presenting the WebView.
  bool get isShowingInteraction =>
      !isClosed && _interaction != null && !_interaction!.isSettled;

  /// Simulates the user dismissing the visible interaction view (tests).
  @visibleForTesting
  Future<void> debugUserDismiss() async {
    _dismissInteraction(const BrowserCompleted<void>(null));
  }

  InAppWebViewSettings _buildSettings() {
    final Set<String>? allowed = _port.config.offlineAllowedHosts;
    final isIOS = defaultTargetPlatform == TargetPlatform.iOS;
    final blockers = <ContentBlocker>[
      // `ContentBlockerActionType.IGNORE_PREVIOUS_RULES` is iOS WKContentRuleList-only;
      // Android enforces `offlineAllowedHosts` in `_onShouldOverrideUrlLoading`
      // and `_onShouldInterceptRequest`.
      if (allowed != null && isIOS) ...<ContentBlocker>[
        for (final String scheme in const <String>['https?', 'wss?'])
          ContentBlocker(
            trigger: ContentBlockerTrigger(urlFilter: '^$scheme://'),
            action: ContentBlockerAction(type: ContentBlockerActionType.BLOCK),
          ),
        for (final String host in allowed)
          for (final String scheme in const <String>['https?', 'wss?'])
            ContentBlocker(
              trigger: ContentBlockerTrigger(
                urlFilter: '^$scheme://${RegExp.escape(host)}[:/]',
              ),
              action: ContentBlockerAction(
                type: ContentBlockerActionType.IGNORE_PREVIOUS_RULES,
              ),
            ),
      ],
    ];
    return InAppWebViewSettings(
      cacheEnabled: false,
      isInspectable: _port.config.inspectable,
      userAgent: initialUserAgent ?? '',
      useShouldOverrideUrlLoading: true,
      useShouldInterceptRequest: allowed != null,
      useOnNavigationResponse: isIOS,
      contentBlockers: blockers,
    );
  }

  bool _isHostAllowed(Uri uri) {
    final Set<String>? allowed = _port.config.offlineAllowedHosts;
    if (allowed == null) return true;
    final String scheme = uri.scheme.toLowerCase();
    if (scheme != 'http' &&
        scheme != 'https' &&
        scheme != 'ws' &&
        scheme != 'wss') {
      return true;
    }
    return allowed.contains(uri.host.toLowerCase());
  }

  Future<BrowserOutcome<void>> _start(CancellationToken? cancel) async {
    final BrowserPendingOp<void> op = _ops.track<void>('openSession', cancel);
    final InAppWebViewSettings settings = _buildSettings();
    final OverlayState? overlay = _port.config.allowInteraction
        ? _port._navKey.currentState?.overlay
        : null;
    try {
      if (overlay != null) {
        final entry = OverlayEntry(
          builder: (BuildContext context) => _SessionOverlayHost(
            visible: _visible,
            onDismiss: () =>
                _dismissInteraction(const BrowserCompleted<void>(null)),
            webView: InAppWebView(
              initialSettings: settings,
              onWebViewCreated: _onCreated,
              shouldOverrideUrlLoading: _onShouldOverrideUrlLoading,
              shouldInterceptRequest: _onShouldInterceptRequest,
              onNavigationResponse: _onNavigationResponse,
              onLoadStart: _onLoadStart,
              onLoadStop: _onLoadStop,
              onReceivedError: _onReceivedError,
              onReceivedHttpError: _onReceivedHttpError,
            ),
          ),
        );
        _overlayEntry = entry;
        overlay.insert(entry);
      } else {
        final headless = HeadlessInAppWebView(
          initialSettings: settings,
          onWebViewCreated: _onCreated,
          shouldOverrideUrlLoading: _onShouldOverrideUrlLoading,
          shouldInterceptRequest: _onShouldInterceptRequest,
          onNavigationResponse: _onNavigationResponse,
          onLoadStart: _onLoadStart,
          onLoadStop: _onLoadStop,
          onReceivedError: _onReceivedError,
          onReceivedHttpError: _onReceivedHttpError,
        );
        _headless = headless;
        await headless.run();
      }
      unawaited(
        _ready.future.then((_) {
          op.settle(const BrowserCompleted<void>(null));
        }),
      );
    } on Object catch (e) {
      op.settle(
        BrowserCapabilityUnavailable<void>(
          'openSession',
          'Failed to create WebView session: $e',
        ),
      );
    }
    return op.future;
  }

  void _onCreated(InAppWebViewController controller) {
    _controller = controller;
    controller.addJavaScriptHandler(
      handlerName: _bridgeName,
      callback: (List<dynamic> args) {
        if (isClosed || args.isEmpty) return null;
        final Object? raw = args.first;
        if (raw is! String) return null;
        _onBridgeMessage(raw);
        return null;
      },
    );
    if (!_ready.isCompleted) _ready.complete(controller);
  }

  void _onBridgeMessage(String raw) {
    if (isClosed || generation < _port._validFrom || _port._backgrounded) {
      return;
    }
    try {
      final Object? decoded = jsonDecode(raw);
      if (decoded is! Map<String, Object?>) return;
      final frameOrigin = decoded['origin'] as String?;
      _channels.dispatch(
        channel: decoded['name'],
        message: decoded['message'],
        documentUrl: _topUrl,
        frameOrigin: frameOrigin == null ? null : Uri.tryParse(frameOrigin),
        onLog: _port._log,
      );
    } on FormatException {
      // Malformed page message; drop.
    }
  }

  Future<NavigationActionPolicy?> _onShouldOverrideUrlLoading(
    InAppWebViewController controller,
    NavigationAction action,
  ) async {
    final Uri? uri = action.request.url?.uriValue;
    if (uri == null) return NavigationActionPolicy.CANCEL;
    if (!BrowserUrlPolicy.isNavigable(uri)) {
      if (action.isForMainFrame) {
        _nav?.refused = uri;
      }
      return NavigationActionPolicy.CANCEL;
    }
    final _PendingNav? nav = _nav;
    if (action.isForMainFrame &&
        nav != null &&
        nav.isLoadData &&
        uri == nav.target) {
      return NavigationActionPolicy.ALLOW;
    }
    if (!_isHostAllowed(uri)) {
      if (action.isForMainFrame) {
        _nav?.op.settle(
          BrowserNavigationFailed<BrowserPage>(
            uri,
            'Blocked by offline allowlist',
          ),
        );
      }
      return NavigationActionPolicy.CANCEL;
    }
    return NavigationActionPolicy.ALLOW;
  }

  Future<NavigationResponseAction?> _onNavigationResponse(
    InAppWebViewController controller,
    NavigationResponse navigationResponse,
  ) async {
    if (navigationResponse.isForMainFrame) {
      _nav?.httpStatus = navigationResponse.response?.statusCode;
    }
    return NavigationResponseAction.ALLOW;
  }

  Future<WebResourceResponse?> _onShouldInterceptRequest(
    InAppWebViewController controller,
    WebResourceRequest request,
  ) async {
    final Uri uri = request.url.uriValue;
    if (_isHostAllowed(uri)) return null;
    return WebResourceResponse(statusCode: 403, reasonPhrase: 'Offline');
  }

  void _onLoadStart(InAppWebViewController controller, WebUri? url) {
    final Uri? uri = url?.uriValue;
    if (uri != null) _topUrl = uri;
  }

  void _onLoadStop(InAppWebViewController controller, WebUri? url) {
    final Uri? uri = url?.uriValue;
    if (uri != null) _topUrl = uri;
    final _PendingNav? nav = _nav;
    if (nav == null || nav.op.isSettled) return;
    final Uri? refused = nav.refused;
    if (refused != null) {
      nav.op.settle(
        BrowserCapabilityUnavailable<BrowserPage>(
          'navigation',
          'Navigation to $refused refused (only http, https, about:blank)',
        ),
      );
      return;
    }
    nav.op.settle(
      BrowserCompleted<BrowserPage>(
        BrowserPage(
          finalUrl: uri ?? nav.target,
          statusCode: nav.httpStatus,
        ),
      ),
    );
  }

  void _onReceivedError(
    InAppWebViewController controller,
    WebResourceRequest request,
    WebResourceError error,
  ) {
    if (request.isForMainFrame != true) return;
    final _PendingNav? nav = _nav;
    if (nav == null || nav.op.isSettled) return;
    final Uri? refused = nav.refused;
    if (refused != null) {
      nav.op.settle(
        BrowserCapabilityUnavailable<BrowserPage>(
          'navigation',
          'Navigation to $refused refused (only http, https, about:blank)',
        ),
      );
      return;
    }
    final Uri failingUrl = request.url.uriValue;
    if (error.type == WebResourceErrorType.NO_PERMISSIONS_TO_READ_FILE ||
        (!nav.isLoadData && !BrowserUrlPolicy.isNavigable(failingUrl))) {
      nav.op.settle(
        const BrowserCapabilityUnavailable<BrowserPage>(
          'navigation',
          'WebView refused a local or disallowed scheme target (only http, https, about:blank)',
        ),
      );
      return;
    }
    nav.op.settle(
      BrowserNavigationFailed<BrowserPage>(
        failingUrl,
        error.description,
      ),
    );
  }

  void _onReceivedHttpError(
    InAppWebViewController controller,
    WebResourceRequest request,
    WebResourceResponse errorResponse,
  ) {
    if (request.isForMainFrame == true) {
      _nav?.httpStatus = errorResponse.statusCode;
    }
  }

  BrowserCancelled<T>? _dead<T>(CancellationToken? cancel) {
    if (_port._backgrounded) return BrowserCancelled<T>('app-backgrounded');
    return BrowserOpTracker.checkAlive<T>(
      closedReason: _closedReason,
      generation: generation,
      validFrom: _port._validFrom,
      cancel: cancel,
    );
  }

  _PendingNav _beginNav(
    Uri url,
    CancellationToken? cancel,
    String opName, {
    bool isLoadData = false,
  }) {
    _nav?.op.cancel('Superseded by a new load');
    final BrowserPendingOp<BrowserPage> op = _ops.track<BrowserPage>(
      opName,
      cancel,
      onCancel: () => unawaited(_controller?.stopLoading()),
    );
    final nav = _PendingNav(op, url, isLoadData: isLoadData);
    _nav = nav;
    unawaited(
      op.future.whenComplete(() {
        if (identical(_nav, nav)) _nav = null;
      }),
    );
    return nav;
  }

  @override
  Future<BrowserOutcome<BrowserPage>> loadUrl(
    Uri url, {
    Map<String, String> headers = const <String, String>{},
    CancellationToken? cancel,
  }) async {
    final BrowserCancelled<BrowserPage>? dead = _dead<BrowserPage>(cancel);
    if (dead != null) return dead;
    final BrowserCapabilityUnavailable<BrowserPage>? refused =
        BrowserUrlPolicy.checkNavigation<BrowserPage>(url, 'loadUrl');
    if (refused != null) return refused;
    if (!_isHostAllowed(url)) {
      return BrowserNavigationFailed<BrowserPage>(
        url,
        'Blocked by offline allowlist',
      );
    }
    final _PendingNav nav = _beginNav(url, cancel, 'loadUrl');
    try {
      await _port._ensureStorageOwner(source);
      await _controller!.loadUrl(
        urlRequest: URLRequest(
          url: WebUri.uri(url),
          headers: headers.isEmpty ? null : headers,
        ),
      );
    } on Object catch (e) {
      nav.op.settle(BrowserNavigationFailed<BrowserPage>(url, '$e'));
    }
    return nav.op.future;
  }

  @override
  Future<BrowserOutcome<BrowserPage>> loadData(
    String html, {
    required Uri baseUrl,
    CancellationToken? cancel,
  }) async {
    final BrowserCancelled<BrowserPage>? dead = _dead<BrowserPage>(cancel);
    if (dead != null) return dead;
    final BrowserCapabilityUnavailable<BrowserPage>? refused =
        BrowserUrlPolicy.checkBaseUrl<BrowserPage>(baseUrl, 'loadData');
    if (refused != null) return refused;
    final _PendingNav nav = _beginNav(
      baseUrl,
      cancel,
      'loadData',
      isLoadData: true,
    );
    try {
      await _controller!.loadData(
        data: html,
        baseUrl: WebUri.uri(baseUrl),
        historyUrl: WebUri.uri(baseUrl),
      );
    } on Object catch (e) {
      nav.op.settle(BrowserNavigationFailed<BrowserPage>(baseUrl, '$e'));
    }
    return nav.op.future;
  }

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
  Future<BrowserOutcome<String>> evaluate(
    String script, {
    CancellationToken? cancel,
  }) async {
    final BrowserCancelled<String>? dead = _dead<String>(cancel);
    if (dead != null) return dead;
    final BrowserPendingOp<String> op = _ops.track<String>('evaluate', cancel);
    unawaited(() async {
      try {
        final CallAsyncJavaScriptResult? res = await _controller!
            .callAsyncJavaScript(
              functionBody: _evaluateBody,
              arguments: <String, dynamic>{'s': script},
            );
        if (op.isSettled) return;
        if (res == null) {
          op.settle(const BrowserCompleted<String>('null'));
          return;
        }
        if (res.error != null) {
          op.settle(BrowserScriptError<String>(res.error!));
          return;
        }
        final Object? raw = res.value;
        if (raw is String) {
          final wire = jsonDecode(raw) as Map<String, Object?>;
          final Object? err = wire['e'];
          if (err is String) {
            op.settle(BrowserScriptError<String>(err));
            return;
          }
          op.settle(BrowserCompleted<String>(wire['ok'] as String? ?? 'null'));
          return;
        }
        op.settle(BrowserCompleted<String>(jsonEncode(raw)));
      } on Object catch (e) {
        op.settle(BrowserScriptError<String>('$e'));
      }
    }());
    return op.future;
  }

  String _channelScript(String name) =>
      '''
(function(){
  var bridge = ${jsonEncode(_bridgeName)};
  var ch = ${jsonEncode(name)};
  Object.defineProperty(window, ch, {
    configurable: true,
    value: Object.freeze({
      postMessage: function(msg) {
        if (window.flutter_inappwebview && window.flutter_inappwebview.callHandler) {
          window.flutter_inappwebview.callHandler(bridge, JSON.stringify({
            name: ch,
            message: String(msg),
            origin: String(window.location && window.location.origin || '')
          }));
        }
      }
    })
  });
})();
''';

  @override
  Future<BrowserOutcome<void>> setMessageHandler(
    String name,
    void Function(String message)? handler,
  ) async {
    final BrowserCancelled<void>? dead = _dead<void>(null);
    if (dead != null) return dead;
    final InAppWebViewController controller = _controller!;
    final groupName = 'mbc-ch-$name';
    try {
      return await _channels.setHandler(
        name,
        handler,
        rebuildStartScripts: () async {
          await controller.removeUserScriptsByGroupName(groupName: groupName);
          if (handler != null) {
            await controller.addUserScript(
              userScript: UserScript(
                groupName: groupName,
                source: _channelScript(name),
                injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
                forMainFrameOnly: false,
              ),
            );
          }
        },
        installScript: (Iterable<String> names) =>
            names.map(_channelScript).join('\n'),
        runInCurrentDocument: (String js) async {
          await controller.evaluateJavascript(source: js);
        },
      );
    } on Object catch (e) {
      return BrowserCapabilityUnavailable<void>(
        'setMessageHandler',
        'Failed to configure message channel "$name": $e',
      );
    }
  }

  @override
  Future<BrowserOutcome<List<BrowserCookie>>> getCookies(
    Uri url, {
    CancellationToken? cancel,
  }) async {
    final BrowserCancelled<List<BrowserCookie>>? dead =
        _dead<List<BrowserCookie>>(cancel);
    if (dead != null) return dead;
    final BrowserCapabilityUnavailable<List<BrowserCookie>>? refused =
        BrowserUrlPolicy.checkBaseUrl<List<BrowserCookie>>(url, 'getCookies');
    if (refused != null) return refused;
    final BrowserPendingOp<List<BrowserCookie>> op = _ops
        .track<List<BrowserCookie>>('getCookies', cancel);
    if (_port._activeStorageSource != source) {
      op.settle(const BrowserCompleted<List<BrowserCookie>>(<BrowserCookie>[]));
      return op.future;
    }
    unawaited(() async {
      try {
        final List<Cookie> raw = await CookieManager.instance().getCookies(
          url: WebUri.uri(url),
        );
        op.settle(
          BrowserCompleted<List<BrowserCookie>>(<BrowserCookie>[
            for (final Cookie c in raw)
              if (_cookieDomainMatches(url.host, c.domain))
                BrowserCookie(
                  name: c.name,
                  value: c.value?.toString() ?? '',
                  domain: c.domain,
                  path: c.path,
                  expires: c.expiresDate == null
                      ? null
                      : DateTime.fromMillisecondsSinceEpoch(
                          c.expiresDate!,
                          isUtc: true,
                        ),
                  secure: c.isSecure ?? false,
                  httpOnly: c.isHttpOnly ?? false,
                ),
          ]),
        );
      } on Object catch (e) {
        op.settle(
          BrowserCapabilityUnavailable<List<BrowserCookie>>(
            'getCookies',
            'Failed to read cookies: $e',
          ),
        );
      }
    }());
    return op.future;
  }

  static final RegExp _invalidCookieToken = RegExp(r'[\r\n;]');

  @override
  Future<BrowserOutcome<void>> setCookie(
    Uri url,
    BrowserCookie cookie, {
    CancellationToken? cancel,
  }) async {
    final BrowserCancelled<void>? dead = _dead<void>(cancel);
    if (dead != null) return dead;
    final BrowserCapabilityUnavailable<void>? refused =
        BrowserUrlPolicy.checkBaseUrl<void>(url, 'setCookie');
    if (refused != null) return refused;
    for (final field in <String?>[
      cookie.name,
      cookie.value,
      cookie.domain,
      cookie.path,
    ]) {
      if (field != null && _invalidCookieToken.hasMatch(field)) {
        return const BrowserCapabilityUnavailable<void>(
          'setCookie',
          'Cookie attribute contains a disallowed control character or semicolon',
        );
      }
    }
    final BrowserPendingOp<void> op = _ops.track<void>('setCookie', cancel);
    unawaited(() async {
      try {
        await _port._ensureStorageOwner(source);
        await CookieManager.instance().setCookie(
          url: WebUri.uri(url),
          name: cookie.name,
          value: cookie.value,
          domain: cookie.domain,
          path: cookie.path ?? '/',
          expiresDate: cookie.expires?.toUtc().millisecondsSinceEpoch,
          isSecure: cookie.secure,
          isHttpOnly: cookie.httpOnly,
        );
        op.settle(const BrowserCompleted<void>(null));
      } on Object catch (e) {
        op.settle(
          BrowserCapabilityUnavailable<void>(
            'setCookie',
            'Failed to set cookie: $e',
          ),
        );
      }
    }());
    return op.future;
  }

  @override
  Future<BrowserOutcome<void>> setUserAgent(
    String userAgent, {
    CancellationToken? cancel,
  }) async {
    final BrowserCancelled<void>? dead = _dead<void>(cancel);
    if (dead != null) return dead;
    final BrowserPendingOp<void> op = _ops.track<void>('setUserAgent', cancel);
    unawaited(() async {
      try {
        await _controller!.setSettings(
          settings: InAppWebViewSettings(userAgent: userAgent),
        );
        op.settle(const BrowserCompleted<void>(null));
      } on Object catch (e) {
        op.settle(
          BrowserCapabilityUnavailable<void>(
            'setUserAgent',
            'Failed to set user agent: $e',
          ),
        );
      }
    }());
    return op.future;
  }

  @override
  Future<BrowserOutcome<void>> showForInteraction({
    required Duration timeout,
    CancellationToken? cancel,
  }) async {
    final BrowserCancelled<void>? dead = _dead<void>(cancel);
    if (dead != null) return dead;
    if (!_port.config.allowInteraction) {
      return const BrowserInteractionRequired<void>(
        'Browser interaction is disabled for this run',
      );
    }
    if (_overlayEntry == null) {
      return const BrowserInteractionRequired<void>(
        'No Flutter overlay is mounted to present browser interaction',
      );
    }
    if (isShowingInteraction) {
      return const BrowserCapabilityUnavailable<void>(
        'showForInteraction',
        'An interaction is already showing',
      );
    }
    final BrowserPendingOp<void> interaction = _interaction =
        BrowserPendingOp<void>(
          'showForInteraction',
          onCancel: () => _visible.value = false,
        )..bindCancellation(cancel);
    _visible.value = true;
    final timer = Timer(timeout, () {
      if (interaction.needInteraction('Interaction timed out after $timeout')) {
        _visible.value = false;
      }
    });
    try {
      return await interaction.future;
    } finally {
      timer.cancel();
      _visible.value = false;
    }
  }

  void _dismissInteraction(BrowserOutcome<void> outcome) {
    _visible.value = false;
    _interaction?.settle(outcome);
  }

  void _cancelAll(String reason) {
    _ops.cancelAll(reason);
    _dismissInteraction(BrowserCancelled<void>(reason));
  }

  Future<BrowserOutcome<void>> _closeInternal(String reason) async {
    if (isClosed) return const BrowserCompleted<void>(null);
    _closedReason = reason;
    _port._sessions.remove(this);
    _cancelAll(reason);
    _channels.clear();
    _overlayEntry?.remove();
    _overlayEntry = null;
    final HeadlessInAppWebView? headless = _headless;
    _headless = null;
    if (headless != null) {
      try {
        await headless.dispose();
      } on Object catch (e) {
        _port._log('dispose headless $id failed: $e');
      }
    }
    _visible.dispose();
    _controller = null;
    try {
      await CookieManager.instance().deleteAllCookies();
      await _wipeWebStorage();
      if (_port._activeStorageSource == source) {
        _port._activeStorageSource = null;
      }
      return const BrowserCompleted<void>(null);
    } on Object catch (e) {
      return BrowserCapabilityUnavailable<void>(
        'close',
        'Storage deletion not confirmed: $e',
      );
    }
  }

  @override
  Future<BrowserOutcome<void>> close() => _closeInternal('Session closed');
}

Future<void> _wipeWebStorage() async {
  if (defaultTargetPlatform == TargetPlatform.iOS ||
      defaultTargetPlatform == TargetPlatform.macOS) {
    await WebStorageManager.instance().removeDataModifiedSince(
      dataTypes: WebsiteDataType.ALL,
      date: DateTime.fromMillisecondsSinceEpoch(0),
    );
  } else {
    await WebStorageManager.instance().deleteAllData();
  }
}

bool _cookieDomainMatches(String host, String? rawDomain) {
  if (rawDomain == null || rawDomain.isEmpty) return true;
  final String h = host.toLowerCase();
  final String d = rawDomain.startsWith('.')
      ? rawDomain.substring(1).toLowerCase()
      : rawDomain.toLowerCase();
  return h == d || h.endsWith('.$d');
}

final class _PendingNav {
  _PendingNav(this.op, this.target, {this.isLoadData = false});

  final BrowserPendingOp<BrowserPage> op;
  final Uri target;
  final bool isLoadData;
  Uri? refused;
  int? httpStatus;
}

final class _SessionOverlayHost extends StatelessWidget {
  const _SessionOverlayHost({
    required this.visible,
    required this.onDismiss,
    required this.webView,
  });

  final ValueNotifier<bool> visible;
  final VoidCallback onDismiss;
  final Widget webView;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: visible,
      builder: (BuildContext context, bool shown, Widget? child) {
        if (!shown) {
          return PositionedDirectional(
            start: -20000,
            top: -20000,
            width: 390,
            height: 844,
            child: IgnorePointer(child: child),
          );
        }
        return PositionedDirectional(
          start: 0,
          end: 0,
          top: 0,
          bottom: 0,
          child: Material(
            color: Theme.of(context).colorScheme.surface,
            child: SafeArea(
              child: Column(
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      const SizedBox(width: 16),
                      const Expanded(
                        child: Text(
                          'Browser verification',
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                      TextButton(
                        onPressed: onDismiss,
                        child: const Text('Close'),
                      ),
                    ],
                  ),
                  Expanded(child: child!),
                ],
              ),
            ),
          ),
        );
      },
      child: webView,
    );
  }
}
