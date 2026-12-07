/// The `BrowserPort` contract (KTD20): source-scoped platform WebView
/// sessions behind one asynchronous, cancellable, generation-fenced API.
///
/// Implementations: the desktop helper (U2), iOS WKWebView (U10), Android
/// app-process WebView (U12), and the fake in `package:source_runtime_testing`.
/// Every implementation runs the reusable contract suite
/// (`runBrowserPortContractSuite`).
library;

import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:meta/meta.dart';
import 'package:source_runtime/src/contracts/cancellation.dart';
import 'package:source_runtime/src/contracts/identity.dart';

/// Result of a browser operation.
sealed class BrowserOutcome<T> {
  const BrowserOutcome();

  /// The value of a completed operation, or `null`.
  T? get valueOrNull => switch (this) {
    BrowserCompleted<T>(:final T value) => value,
    _ => null,
  };
}

/// The operation completed.
final class BrowserCompleted<T> extends BrowserOutcome<T> {
  const BrowserCompleted(this.value);

  final T value;

  @override
  String toString() => 'BrowserCompleted($value)';
}

/// The operation was cancelled, its session closed, or its generation fenced.
/// A fenced operation never resolves a newer request.
final class BrowserCancelled<T> extends BrowserOutcome<T> {
  const BrowserCancelled(this.reason);

  final String reason;

  @override
  String toString() => 'BrowserCancelled($reason)';
}

/// The page needs a visible user interaction (for example a challenge), or
/// no display is available to show one.
final class BrowserInteractionRequired<T> extends BrowserOutcome<T> {
  const BrowserInteractionRequired(this.reason);

  final String reason;

  @override
  String toString() => 'BrowserInteractionRequired($reason)';
}

/// The platform cannot perform [operation] (a rejected scheme, a missing
/// WebView runtime, an unsupported interception tier, unconfirmed storage
/// deletion). Never answered with an empty value.
final class BrowserCapabilityUnavailable<T> extends BrowserOutcome<T> {
  const BrowserCapabilityUnavailable(this.operation, this.reason);

  final String operation;
  final String reason;

  @override
  String toString() => 'BrowserCapabilityUnavailable($operation: $reason)';
}

/// Navigation to [url] failed (network error, TLS failure, aborted load).
final class BrowserNavigationFailed<T> extends BrowserOutcome<T> {
  const BrowserNavigationFailed(this.url, this.reason);

  final Uri url;
  final String reason;

  @override
  String toString() => 'BrowserNavigationFailed($url: $reason)';
}

/// The evaluated script threw (only [BrowserSession.evaluate] returns this).
///
/// Callers that need Android `evaluateJavascript` semantics (where a throwing
/// script returns `null`) use [BrowserEvaluateCompat.androidCompatible].
final class BrowserScriptError<T> extends BrowserOutcome<T> {
  const BrowserScriptError(this.message);

  /// The engine's description of the thrown value (for example
  /// `Error: boom`). May include page text; never contains host secrets.
  final String message;

  @override
  String toString() => 'BrowserScriptError($message)';
}

/// Android `WebView.evaluateJavascript` semantics for [BrowserSession.evaluate].
extension BrowserEvaluateCompat on BrowserOutcome<String> {
  /// This outcome with a [BrowserScriptError] replaced by the JSON text
  /// `null`, which is what Android reports for a script that throws. The
  /// Tachi `android.webkit` shim maps `evaluate` through this.
  BrowserOutcome<String> get androidCompatible => switch (this) {
    BrowserScriptError<String>() => const BrowserCompleted<String>('null'),
    final BrowserOutcome<String> other => other,
  };
}

/// Scheme rules for every load, navigation, redirect and base URL (KTD20).
///
/// Allowed: `http`, `https`, and `about:blank`; `loadData` content needs an
/// http(s) base URL. `file:` and every other local or app-custom scheme are
/// rejected with [BrowserCapabilityUnavailable], at the port and in each
/// platform's navigation delegate, so sandboxed sources cannot read local
/// files through a browser.
abstract final class BrowserUrlPolicy {
  static const Set<String> _webSchemes = <String>{'http', 'https'};

  /// Whether [url] may be loaded or navigated to (including redirects).
  static bool isNavigable(Uri url) => _isWeb(url) || isAboutBlank(url);

  /// Whether [url] is an acceptable `loadData` base URL.
  static bool isAllowedBaseUrl(Uri url) => _isWeb(url);

  /// Whether [url] is exactly `about:blank`.
  static bool isAboutBlank(Uri url) => url.scheme == 'about' && url.path == 'blank' && !url.hasQuery;

  /// Failure for a rejected navigation target, or `null` if allowed.
  static BrowserCapabilityUnavailable<T>? checkNavigation<T>(Uri url, String operation) => isNavigable(url)
      ? null
      : BrowserCapabilityUnavailable<T>(
          operation,
          'Scheme "${url.scheme}" is not allowed (only http, https, about:blank)',
        );

  /// Failure for a rejected base URL, or `null` if allowed.
  static BrowserCapabilityUnavailable<T>? checkBaseUrl<T>(Uri url, String operation) => isAllowedBaseUrl(url)
      ? null
      : BrowserCapabilityUnavailable<T>(operation, 'Base URL scheme "${url.scheme}" is not allowed (only http, https)');

  static bool _isWeb(Uri url) => _webSchemes.contains(url.scheme) && url.host.isNotEmpty;
}

/// The page side of [BrowserSession.setMessageHandler] (KTD20).
///
/// While a handler is registered for channel `name`, every frame of the
/// session's pages sees a global object `window.<name>` with one method,
/// `postMessage(message)`, where `message` is a string. The Tachi shim's
/// `addJavascriptInterface` fallback (an object with `void postMessage`)
/// and Paperback's `executeInWebView` both rely on exactly this shape, so
/// a page script written for Android's `JavascriptInterface` runs unchanged.
///
/// - **Availability:** the object exists in the current page as soon as the
///   handler is registered, and is injected at document start in every page
///   loaded afterwards, until the handler is removed.
/// - **Origin rule:** a message is delivered only when the frame that posted
///   it has the same origin (scheme, host, port) as the session's current
///   top-level document, and that document was loaded from http(s) (by
///   [BrowserSession.loadUrl] after redirects, or by
///   [BrowserSession.loadData] with its http(s) base URL). Messages from
///   cross-origin frames, and from `about:blank` or other opaque-origin
///   documents, are dropped silently: the page learns nothing and the
///   handler is not called.
/// - **Payload:** a non-string argument is dropped. Delivery is
///   asynchronous and in posting order for one frame.
/// - **No return value:** `postMessage` returns `undefined`; synchronous
///   `@JavascriptInterface` return values are not emulated (KTD20).
abstract final class BrowserMessageChannel {
  static final RegExp _identifier = RegExp(r'^[A-Za-z_$][A-Za-z0-9_$]*$');

  /// Whether [name] can be a channel: a plain JavaScript identifier, so
  /// `window.<name>` needs no quoting.
  ///
  /// The contract reserves no identifier, so `ipc` is valid: a Tachi
  /// extension's `addJavascriptInterface(obj, name)` may use any name.
  /// An implementation must therefore not occupy a `window.<identifier>`
  /// global with its own transport. In particular wry's IPC handler defines
  /// `window.ipc` as a non-writable, non-configurable property (verified in
  /// wry 0.57.3 for WebView2, WKWebView and WebKitGTK), so a wry-based
  /// helper must not enable it. It registers its own engine message handler
  /// instead (WebView2 `WebMessageReceived`, a WebKit script message handler
  /// under a private name), as wry only injects `window.ipc` when its IPC
  /// handler is set.
  static bool isValidName(String name) => _identifier.hasMatch(name);

  /// Failure for an invalid channel [name], or `null` if valid.
  static BrowserCapabilityUnavailable<T>? checkName<T>(String name) => isValidName(name)
      ? null
      : BrowserCapabilityUnavailable<T>(
          'setMessageHandler',
          'Channel name "$name" is not a JavaScript identifier',
        );

  /// The script a page runs to post [message] on channel [name]; the form
  /// the contract suite and worker shims use.
  static String postScript(String name, String message) => 'window.$name.postMessage(${jsonEncode(message)})';

  /// Whether a message posted by a frame at [frameOrigin] may reach the
  /// handler of a session whose top-level document is [documentUrl].
  static bool accepts({required Uri documentUrl, required Uri frameOrigin}) {
    if (!BrowserUrlPolicy.isAllowedBaseUrl(documentUrl) || !BrowserUrlPolicy.isAllowedBaseUrl(frameOrigin)) {
      return false;
    }
    return documentUrl.origin == frameOrigin.origin;
  }

  /// Script that removes a previously injected channel object from `window`.
  static String deleteScript(String name) => 'try { delete window[${jsonEncode(name)}]; } catch (e) {} void 0;';

  static final Random _random = Random.secure();

  /// Generates an unguessable private bridge identifier for a browser session.
  static String randomBridgeName() =>
      'srt${List<String>.generate(8, (_) => _random.nextInt(256).toRadixString(16).padLeft(2, '0')).join()}';
}

/// Manages a [BrowserSession]'s registered page-to-host message channels,
/// validating names, updating document-start and current-document scripts, and
/// checking frame origins before dispatching messages.
final class BrowserChannelRegistry {
  final Map<String, void Function(String message)> _channels = <String, void Function(String message)>{};

  bool get isEmpty => _channels.isEmpty;
  bool get isNotEmpty => _channels.isNotEmpty;
  Iterable<String> get names => _channels.keys;

  void clear() => _channels.clear();

  /// Registers or removes [handler] for [name], invoking [rebuildStartScripts]
  /// and [runInCurrentDocument] only when the set of channel names changes.
  Future<BrowserOutcome<void>> setHandler(
    String name,
    void Function(String message)? handler, {
    required Future<void> Function() rebuildStartScripts,
    required Future<void> Function(String script) runInCurrentDocument,
    required String Function(Iterable<String> names) installScript,
  }) async {
    final BrowserCapabilityUnavailable<void>? invalid = BrowserMessageChannel.checkName<void>(name);
    if (invalid != null) return invalid;
    final bool existed = _channels.containsKey(name);
    if (handler == null) {
      if (!existed) return const BrowserCompleted<void>(null);
      _channels.remove(name);
      await rebuildStartScripts();
      await runInCurrentDocument(BrowserMessageChannel.deleteScript(name));
    } else {
      _channels[name] = handler;
      if (!existed) {
        await rebuildStartScripts();
        await runInCurrentDocument(installScript(<String>[name]));
      }
    }
    return const BrowserCompleted<void>(null);
  }

  /// Dispatches [message] on [channel] if a handler is registered and
  /// [frameOrigin] matches [documentUrl] under [BrowserMessageChannel.accepts].
  void dispatch({
    required Object? channel,
    required Object? message,
    required Uri? documentUrl,
    required Uri? frameOrigin,
    void Function(String line)? onLog,
  }) {
    if (channel is! String || message is! String) return;
    final void Function(String)? handler = _channels[channel];
    if (handler == null) return;
    if (documentUrl == null || frameOrigin == null) {
      onLog?.call('dropped a "$channel" message: unreadable document or frame origin');
      return;
    }
    if (!BrowserMessageChannel.accepts(documentUrl: documentUrl, frameOrigin: frameOrigin)) {
      onLog?.call('dropped a "$channel" message: frame origin $frameOrigin, document $documentUrl');
      return;
    }
    try {
      handler(message);
    } on Object catch (e) {
      onLog?.call('message handler for channel "$channel" threw: $e');
    }
  }
}

/// Request to open a source-scoped browser session.
@immutable
final class BrowserSessionRequest {
  const BrowserSessionRequest({required this.source, required this.generation, this.userAgent});

  /// The source the session belongs to; storage is scoped to it.
  final SourceIdentity source;

  /// Runtime generation that opened the session (see [BrowserPort.fence]).
  final int generation;

  final String? userAgent;
}

/// A page after a completed load.
@immutable
final class BrowserPage {
  const BrowserPage({required this.finalUrl, this.statusCode});

  /// URL after redirects.
  final Uri finalUrl;
  final int? statusCode;
}

/// A cookie read from or written to a session.
@immutable
final class BrowserCookie {
  const BrowserCookie({
    required this.name,
    required this.value,
    this.domain,
    this.path,
    this.expires,
    this.secure = false,
    this.httpOnly = false,
  });

  factory BrowserCookie.fromJson(Map<String, Object?> json) => BrowserCookie(
    name: json['name']! as String,
    value: json['value']! as String,
    domain: json['domain'] as String?,
    path: json['path'] as String?,
    expires: json['expires'] == null ? null : DateTime.parse(json['expires']! as String),
    secure: json['secure'] as bool? ?? false,
    httpOnly: json['httpOnly'] as bool? ?? false,
  );

  final String name;
  final String value;
  final String? domain;
  final String? path;
  final DateTime? expires;
  final bool secure;
  final bool httpOnly;

  /// Whether this cookie is sent to [host] (RFC 6265 domain matching): the
  /// host equals the domain (a leading dot ignored) or is a subdomain of it,
  /// so `example.com` never matches `evilexample.com`. A cookie without a
  /// domain matches any host; the session's store is already scoped.
  bool matches(String host) {
    final String? d = domain;
    if (d == null) return true;
    final String bare = (d.startsWith('.') ? d.substring(1) : d).toLowerCase();
    final String h = host.toLowerCase();
    return h == bare || h.endsWith('.$bare');
  }

  /// Whether this cookie applies to [url] (scheme, domain, and path).
  ///
  /// When [hostOnlyWithoutLeadingDot] is true (as with `NSHTTPCookie`), a
  /// domain without a leading `.` matches only the exact host.
  bool matchesUrl(Uri url, {bool hostOnlyWithoutLeadingDot = false}) {
    if (secure && url.scheme != 'https') return false;
    final String? d = domain;
    if (d != null) {
      final String host = url.host.toLowerCase();
      final String lower = d.toLowerCase();
      final bool domainOk = hostOnlyWithoutLeadingDot
          ? (lower.startsWith('.') ? (host == lower.substring(1) || host.endsWith(lower)) : host == lower)
          : matches(host);
      if (!domainOk) return false;
    }
    final String? p = path;
    if (p == null || p.isEmpty || p == '/') return true;
    final String requestPath = url.path.isEmpty ? '/' : url.path;
    return requestPath == p || requestPath.startsWith(p.endsWith('/') ? p : '$p/');
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'name': name,
    'value': value,
    'domain': domain,
    'path': path,
    'expires': expires?.toUtc().toIso8601String(),
    'secure': secure,
    'httpOnly': httpOnly,
  };
}

/// Platform WebView access for sources.
abstract interface class BrowserPort {
  /// Startup cleanup: removes all source browser data a previous process may
  /// have left behind. Implementations with persistent stores call this when
  /// the helper or app process starts, before opening any session.
  Future<BrowserOutcome<void>> wipeAllSourceData();

  /// Opens a session with storage scoped to [BrowserSessionRequest.source].
  Future<BrowserOutcome<BrowserSession>> openSession(BrowserSessionRequest request, {CancellationToken? cancel});

  /// Fences every session and pending operation whose generation is lower
  /// than [generation]: pending operations resolve as [BrowserCancelled] and
  /// late platform callbacks are discarded.
  Future<void> fence(int generation);
}

/// One source-scoped browser session.
abstract interface class BrowserSession {
  String get id;

  SourceIdentity get source;

  int get generation;

  /// Loads [url]; redirects are checked against [BrowserUrlPolicy].
  Future<BrowserOutcome<BrowserPage>> loadUrl(
    Uri url, {
    Map<String, String> headers = const <String, String>{},
    CancellationToken? cancel,
  });

  /// Loads [html] with an http(s) [baseUrl].
  Future<BrowserOutcome<BrowserPage>> loadData(String html, {required Uri baseUrl, CancellationToken? cancel});

  /// Evaluates [script] in the current page; returns its JSON-encoded result.
  ///
  /// When the script's completion value is a promise (any thenable),
  /// `evaluate` awaits it and returns the JSON of the settled value; a
  /// rejected promise is a throwing script. `undefined` and values JSON
  /// cannot encode read as `null`.
  Future<BrowserOutcome<String>> evaluate(String script, {CancellationToken? cancel});

  /// Registers (or with `null` removes) a handler for messages the page
  /// posts on channel [name]. See [BrowserMessageChannel] for the page-side
  /// API (`window.<name>.postMessage(string)`) and the origin rule every
  /// implementation enforces. An invalid [name] fails with
  /// [BrowserCapabilityUnavailable].
  Future<BrowserOutcome<void>> setMessageHandler(String name, void Function(String message)? handler);

  Future<BrowserOutcome<List<BrowserCookie>>> getCookies(Uri url, {CancellationToken? cancel});

  Future<BrowserOutcome<void>> setCookie(Uri url, BrowserCookie cookie, {CancellationToken? cancel});

  Future<BrowserOutcome<void>> setUserAgent(String userAgent, {CancellationToken? cancel});

  /// Shows the page for a user interaction, bounded by [timeout].
  ///
  /// Completion (protocol 1.3), one outcome per way the interaction ends:
  /// - **The user closes the window:** [BrowserCompleted]. The session stays
  ///   open with whatever the user left in it (cookies, storage, page).
  /// - **[cancel] fires:** the window is hidden and the call returns
  ///   [BrowserCancelled]; the session stays open and usable. This is how a
  ///   page's completion signal ends the interaction: see
  ///   [showBrowserInteraction], which callers use instead of calling this
  ///   directly.
  /// - **[timeout] elapses:** the window is hidden and the call returns
  ///   [BrowserInteractionRequired] naming the timeout; the session stays
  ///   open.
  /// - **The session closes or its generation is fenced:** [BrowserCancelled].
  /// - **No display:** [BrowserInteractionRequired] at once.
  ///
  /// Only one of these settles the call; the window is never left shown
  /// after it returns.
  Future<BrowserOutcome<void>> showForInteraction({required Duration timeout, CancellationToken? cancel});

  /// Closes the session and deletes its cookies and web storage. Returns
  /// [BrowserCapabilityUnavailable] if deletion cannot be confirmed (KTD9).
  Future<BrowserOutcome<void>> close();
}

/// How a visible browser interaction ended (protocol 1.3).
enum BrowserInteractionEnd {
  /// The user closed the window.
  closedByUser('closed'),

  /// The page signalled completion (through a message, a navigation, or a
  /// cookie the caller watches), and the caller ended the interaction.
  completedByPage('completed');

  const BrowserInteractionEnd(this.wire);

  /// The `host.browser.show` reply's `outcome` value.
  final String wire;

  static BrowserInteractionEnd? fromWire(String? wire) {
    for (final BrowserInteractionEnd e in values) {
      if (e.wire == wire) return e;
    }
    return null;
  }
}

/// Shows [session] for a user interaction with the protocol 1.3 completion
/// rules; every caller (the desktop reverse bridge, in-app adapters) uses
/// this rather than [BrowserSession.showForInteraction] directly.
///
/// The interaction ends at the first of:
/// - **The user closes the window:**
///   `BrowserCompleted(BrowserInteractionEnd.closedByUser)`.
/// - **[completion] completes** (the page signalled completion): the window
///   is hidden through the show's cancel token, and the result is
///   `BrowserCompleted(BrowserInteractionEnd.completedByPage)`.
/// - **[timeout] elapses:** [BrowserInteractionRequired] naming the timeout.
///   This helper enforces the bound itself, so it holds even if the port
///   overruns its own.
/// - **[cancel] fires, or the session closes or is fenced:**
///   [BrowserCancelled].
///
/// Any other port outcome (no display, an unavailable capability) is
/// returned as is. The session stays open in every case.
Future<BrowserOutcome<BrowserInteractionEnd>> showBrowserInteraction(
  BrowserSession session, {
  required Duration timeout,
  Future<void>? completion,
  CancellationToken? cancel,
}) async {
  if (cancel?.isCancelled ?? false) {
    return BrowserCancelled<BrowserInteractionEnd>(cancel!.reason ?? 'cancelled');
  }
  final hide = CancellationSource();
  _InteractionStop? stop;
  void end(_InteractionStop why, String reason) {
    if (stop != null) return;
    stop = why;
    hide.cancel(reason);
  }

  final timer = Timer(timeout, () => end(_InteractionStop.timeout, 'Interaction not completed within $timeout'));
  unawaited(completion?.then((_) => end(_InteractionStop.completed, 'The page signalled completion'), onError: (_) {}));
  unawaited(cancel?.whenCancelled.then((_) => end(_InteractionStop.cancelled, cancel.reason ?? 'cancelled')));
  final BrowserOutcome<void> shown;
  try {
    shown = await session.showForInteraction(timeout: timeout, cancel: hide.token);
  } finally {
    timer.cancel();
  }
  return switch (shown) {
    BrowserCompleted<void>() when stop == _InteractionStop.completed => const BrowserCompleted<BrowserInteractionEnd>(
      BrowserInteractionEnd.completedByPage,
    ),
    BrowserCompleted<void>() => const BrowserCompleted<BrowserInteractionEnd>(BrowserInteractionEnd.closedByUser),
    BrowserCancelled<void>(:final String reason) => switch (stop) {
      _InteractionStop.completed => const BrowserCompleted<BrowserInteractionEnd>(
        BrowserInteractionEnd.completedByPage,
      ),
      _InteractionStop.timeout => BrowserInteractionRequired<BrowserInteractionEnd>(reason),
      _InteractionStop.cancelled || null => BrowserCancelled<BrowserInteractionEnd>(reason),
    },
    BrowserInteractionRequired<void>(:final String reason) => BrowserInteractionRequired<BrowserInteractionEnd>(reason),
    BrowserCapabilityUnavailable<void>(:final String operation, :final String reason) =>
      BrowserCapabilityUnavailable<BrowserInteractionEnd>(operation, reason),
    BrowserNavigationFailed<void>(:final Uri url, :final String reason) =>
      BrowserNavigationFailed<BrowserInteractionEnd>(url, reason),
    BrowserScriptError<void>(:final String message) => BrowserScriptError<BrowserInteractionEnd>(message),
  };
}

enum _InteractionStop { completed, timeout, cancelled }

/// One settle-once pending operation of a [BrowserSession].
final class BrowserPendingOp<T> {
  BrowserPendingOp(this.operation, {this.survivesBackground = false, this.onCancel});

  final String operation;
  final bool survivesBackground;
  void Function()? onCancel;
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

  bool cancel(String reason) => settle(BrowserCancelled<T>(reason));

  bool needInteraction(String reason) => settle(BrowserInteractionRequired<T>(reason));

  void bindCancellation(CancellationToken? cancel) {
    if (cancel == null) return;
    _cancelSub = cancel.whenCancelled.asStream().listen((_) {
      if (this.cancel(cancel.reason ?? 'cancelled')) onCancel?.call();
    });
  }
}

/// Tracks a [BrowserSession]'s in-flight [BrowserPendingOp]s and enforces
/// closed / fenced / cancelled guards uniformly across platform ports.
final class BrowserOpTracker {
  final Set<BrowserPendingOp<Object?>> _pending = <BrowserPendingOp<Object?>>{};

  int get pendingCount => _pending.where((BrowserPendingOp<Object?> o) => !o.isSettled).length;

  BrowserPendingOp<T> track<T>(
    String operation,
    CancellationToken? cancel, {
    bool survivesBackground = false,
    void Function()? onCancel,
  }) {
    final op = BrowserPendingOp<T>(operation, survivesBackground: survivesBackground, onCancel: onCancel)
      ..bindCancellation(cancel);
    _pending.add(op as BrowserPendingOp<Object?>);
    unawaited(op.future.whenComplete(() => _pending.remove(op)));
    return op;
  }

  /// Cancels all tracked operations (skipping background survivors when
  /// [keepBackgroundSurvivors] is true). Returns whether any op settled.
  bool cancelAll(String reason, {bool keepBackgroundSurvivors = false}) {
    var settledAny = false;
    for (final BrowserPendingOp<Object?> op in _pending.toList()) {
      if (keepBackgroundSurvivors && op.survivesBackground) continue;
      if (op.cancel(reason)) settledAny = true;
    }
    return settledAny;
  }

  /// Settles all tracked operations as [BrowserInteractionRequired] (skipping
  /// background survivors when [keepBackgroundSurvivors] is true). Returns
  /// whether any op settled.
  bool needInteractionAll(String reason, {bool keepBackgroundSurvivors = false}) {
    var settledAny = false;
    for (final BrowserPendingOp<Object?> op in _pending.toList()) {
      if (keepBackgroundSurvivors && op.survivesBackground) continue;
      if (op.needInteraction(reason)) settledAny = true;
    }
    return settledAny;
  }

  /// Returns [BrowserCancelled] when the session is closed, fenced, or
  /// [cancel] fired; `null` otherwise.
  static BrowserCancelled<T>? checkAlive<T>({
    required String? closedReason,
    required int generation,
    required int validFrom,
    CancellationToken? cancel,
  }) {
    if (closedReason != null) return BrowserCancelled<T>(closedReason);
    if (generation < validFrom) return BrowserCancelled<T>('Generation $generation is fenced');
    if (cancel?.isCancelled ?? false) return BrowserCancelled<T>(cancel!.reason ?? 'cancelled');
    return null;
  }
}
