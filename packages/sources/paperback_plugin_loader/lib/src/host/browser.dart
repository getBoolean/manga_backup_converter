import 'dart:async';
import 'dart:convert';

import 'package:source_runtime/source_contracts.dart';

/// A failed browser step; [failure] is reported as the operation's failure.
final class PaperbackBrowserException implements Exception {
  const PaperbackBrowserException(this.failure);

  final SourceFailure failure;

  @override
  String toString() => 'PaperbackBrowserException($failure)';
}

/// The context of one Paperback `executeInWebView` call.
final class WebViewExecution {
  const WebViewExecution({
    required this.html,
    required this.baseUrl,
    required this.inject,
    this.userAgent,
    this.cookies = const <BrowserCookie>[],
  });

  factory WebViewExecution.fromJs(Map<String, Object?> json) => WebViewExecution(
    html: json['html'] as String? ?? '',
    baseUrl: json['baseUrl'] as String? ?? '',
    inject: json['inject'] as String? ?? '',
    userAgent: json['userAgent'] as String?,
    cookies: <BrowserCookie>[
      for (final Object? c in json['cookies'] as List<Object?>? ?? const <Object?>[])
        if (c is Map<String, Object?> && c['name'] is String && c['value'] is String)
          BrowserCookie(
            name: c['name']! as String,
            value: c['value']! as String,
            domain: c['domain'] as String?,
            path: c['path'] as String?,
            expires: c['expires'] is String ? DateTime.tryParse(c['expires']! as String) : null,
          ),
    ],
  );

  final String html;
  final String baseUrl;

  /// A function body; its (possibly asynchronous) return value is the result.
  final String inject;
  final String? userAgent;
  final List<BrowserCookie> cookies;
}

/// A Paperback 0.8 `getCloudflareBypassRequestAsync()` request, as the host
/// adapter hands it over.
final class CloudflareBypass {
  const CloudflareBypass({
    required this.url,
    this.headers = const <String, String>{},
    this.userAgent,
    this.cookies = const <BrowserCookie>[],
  });

  factory CloudflareBypass.fromJs(Map<String, Object?> json) => CloudflareBypass(
    url: json['url'] as String? ?? '',
    headers: <String, String>{
      for (final MapEntry<String, Object?> h
          in (json['headers'] as Map<String, Object?>? ?? const <String, Object?>{}).entries)
        if (h.value != null) h.key: '${h.value}',
    },
    userAgent: json['userAgent'] as String?,
    cookies: WebViewExecution.fromJs(<String, Object?>{'cookies': json['cookies']}).cookies,
  );

  final String url;
  final Map<String, String> headers;
  final String? userAgent;
  final List<BrowserCookie> cookies;
}

final class _PageState {
  const _PageState({required this.challenged, this.userAgent});

  final bool challenged;
  final String? userAgent;
}

/// Runs Paperback `executeInWebView` (0.9) and `getCloudflareBypassRequestAsync`
/// (0.8) directly over a [BrowserPort].
final class PaperbackBrowser {
  PaperbackBrowser(
    this.port, {
    required this.source,
    required this.resultTimeout,
    this.interactionTimeout,
    this.generation = 1,
    this.pauseDeadline,
    this.resumeDeadline,
  });

  final BrowserPort port;
  final SourceIdentity source;
  final Duration resultTimeout;
  final Duration? interactionTimeout;
  final int generation;
  final void Function()? pauseDeadline;
  final void Function()? resumeDeadline;

  static const String resultChannel = '__pbResult';

  Future<Map<String, Object?>> execute(WebViewExecution context, CancellationToken cancel) async {
    final Uri? base = Uri.tryParse(context.baseUrl);
    if (base == null || !BrowserUrlPolicy.isAllowedBaseUrl(base)) {
      throw PaperbackBrowserException(
        CapabilityUnavailableFailure(
          'host.browser.loadData',
          'executeInWebView needs an http(s) baseUrl, got "${context.baseUrl}"',
        ),
      );
    }
    final BrowserSession session = _unwrap(
      await port.openSession(
        BrowserSessionRequest(source: source, generation: generation, userAgent: context.userAgent),
        cancel: cancel,
      ),
    );
    try {
      for (final BrowserCookie cookie in context.cookies) {
        _unwrap(await session.setCookie(base, cookie, cancel: cancel));
      }
      final result = Completer<String>();
      _unwrap(
        await session.setMessageHandler(resultChannel, (String message) {
          if (!result.isCompleted) result.complete(message);
        }),
      );
      _unwrap(await session.loadData(context.html, baseUrl: base, cancel: cancel));
      unawaited(
        session
            .evaluate(_runner(context.inject), cancel: cancel)
            .then(
              (BrowserOutcome<String> outcome) {
                if (result.isCompleted) return;
                switch (outcome) {
                  case BrowserCompleted<String>(:final String value):
                    final Object? settled = _tryDecode(value);
                    if (settled is Map<String, Object?> &&
                        (settled.containsKey('ok') || settled.containsKey('error'))) {
                      result.complete(jsonEncode(settled));
                    }
                  case BrowserScriptError<String>(:final String message):
                    result.completeError(
                      PaperbackBrowserException(SourceErrorFailure('executeInWebView script threw: $message')),
                    );
                  default:
                    result.completeError(PaperbackBrowserException(_failureOf(outcome)));
                }
              },
              onError: (Object e, StackTrace st) {
                if (!result.isCompleted) result.completeError(e, st);
              },
            ),
      );
      final String message =
          await Future.any(<Future<String>>[
            result.future,
            cancel.whenCancelled.then<String>(
              (_) => throw PaperbackBrowserException(CancelledFailure(cancel.reason ?? 'cancelled')),
            ),
          ]).timeout(
            resultTimeout,
            onTimeout: () => throw PaperbackBrowserException(
              TimeoutFailure('executeInWebView produced no result within ${resultTimeout.inMilliseconds} ms'),
            ),
          );
      final Object? decoded = jsonDecode(message);
      if (decoded is! Map<String, Object?>) {
        throw const PaperbackBrowserException(SourceErrorFailure('executeInWebView returned a malformed result'));
      }
      if (decoded['error'] != null) {
        throw PaperbackBrowserException(SourceErrorFailure('executeInWebView script threw: ${decoded['error']}'));
      }
      final List<BrowserCookie> cookies = _unwrap(await session.getCookies(base, cancel: cancel));
      return <String, Object?>{
        'result': decoded['ok'],
        'cookies': <Object?>[for (final BrowserCookie c in cookies) c.toJson()],
      };
    } finally {
      await session.close();
    }
  }

  Future<Map<String, Object?>> bypassCloudflare(
    CloudflareBypass request,
    CancellationToken cancel, {
    required Duration autoSolveWait,
    Duration pollInterval = const Duration(milliseconds: 500),
  }) async {
    final Uri? url = Uri.tryParse(request.url);
    if (url == null || !BrowserUrlPolicy.isNavigable(url) || BrowserUrlPolicy.isAboutBlank(url)) {
      throw PaperbackBrowserException(
        CapabilityUnavailableFailure(
          'host.browser.load',
          'The Cloudflare bypass needs an http(s) URL, got "${request.url}"',
        ),
      );
    }
    final BrowserSession session = _unwrap(
      await port.openSession(
        BrowserSessionRequest(source: source, generation: generation, userAgent: request.userAgent),
        cancel: cancel,
      ),
    );
    try {
      for (final BrowserCookie cookie in request.cookies) {
        _unwrap(await session.setCookie(url, cookie, cancel: cancel));
      }
      _unwrap(await session.loadUrl(url, headers: request.headers, cancel: cancel));
      _PageState state = await _pageState(session, cancel);
      final waited = Stopwatch()..start();
      while (state.challenged && waited.elapsed < autoSolveWait) {
        await Future<void>.delayed(pollInterval);
        if (cancel.isCancelled) throw PaperbackBrowserException(CancelledFailure(cancel.reason ?? 'cancelled'));
        state = await _pageState(session, cancel);
      }
      if (state.challenged) {
        final Duration? timeout = interactionTimeout;
        if (timeout == null) {
          throw const PaperbackBrowserException(
            InteractionRequiredFailure('Visible browser interactions are disabled for this run'),
          );
        }
        pauseDeadline?.call();
        try {
          _unwrap(await showBrowserInteraction(session, timeout: timeout, cancel: cancel));
        } finally {
          resumeDeadline?.call();
        }
        state = await _pageState(session, cancel);
        if (state.challenged) {
          throw PaperbackBrowserException(
            InteractionRequiredFailure('The Cloudflare challenge at $url was not solved'),
          );
        }
      }
      final List<BrowserCookie> cookies = _unwrap(await session.getCookies(url, cancel: cancel));
      return <String, Object?>{
        'userAgent': state.userAgent ?? request.userAgent,
        'cookies': <Object?>[for (final BrowserCookie c in cookies) c.toJson()],
      };
    } finally {
      await session.close();
    }
  }

  Future<_PageState> _pageState(BrowserSession session, CancellationToken cancel) async {
    final String raw = _unwrap(await session.evaluate(_challengeProbe, cancel: cancel));
    final Object? decoded = _tryDecode(raw);
    if (decoded is! Map<String, Object?>) return const _PageState(challenged: true);
    return _PageState(challenged: decoded['challenged'] != false, userAgent: decoded['userAgent'] as String?);
  }

  static T _unwrap<T>(BrowserOutcome<T> outcome) => switch (outcome) {
    BrowserCompleted<T>(:final T value) => value,
    _ => throw PaperbackBrowserException(_failureOf(outcome)),
  };

  static SourceFailure _failureOf(BrowserOutcome<Object?> outcome) => switch (outcome) {
    BrowserCancelled<Object?>(:final String reason) => CancelledFailure(reason),
    BrowserInteractionRequired<Object?>(:final String reason) => InteractionRequiredFailure(reason),
    BrowserCapabilityUnavailable<Object?>(:final String operation, :final String reason) =>
      CapabilityUnavailableFailure(operation, reason),
    BrowserNavigationFailed<Object?>(:final Uri url, :final String reason) => SourceErrorFailure(
      'Navigation to $url failed: $reason',
    ),
    BrowserScriptError<Object?>(:final String message) => SourceErrorFailure(message),
    BrowserCompleted<Object?>() => throw StateError('unexpected completed outcome'),
  };

  static Object? _tryDecode(String text) {
    try {
      final Object? v = jsonDecode(text);
      return v is String ? _tryDecode(v) : v;
    } on FormatException {
      return null;
    }
  }

  static const String _challengeProbe = '''
(function () {
  var t = String(document.title || '');
  var h = document.documentElement ? String(document.documentElement.innerHTML) : '';
  return {
    challenged: /just a moment|attention required/i.test(t) || /challenge-platform|cf-chl|_cf_chl_opt/i.test(h),
    userAgent: String(navigator.userAgent)
  };
})()''';

  static String _runner(String inject) =>
      '''
(function () {
  const post = (v) => { try { window.$resultChannel.postMessage(JSON.stringify(v)); } catch (_) {} };
  return Promise.resolve()
    .then(async () => { const r = await (async function () {
$inject
    })(); return { ok: r === undefined ? null : r }; })
    .catch((e) => ({ error: String((e && e.message) || e) }))
    .then((v) => { post(v); return v; });
})()''';
}
