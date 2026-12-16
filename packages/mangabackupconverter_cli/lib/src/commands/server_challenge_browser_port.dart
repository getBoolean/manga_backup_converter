import 'dart:async';

import 'package:source_runtime/source_contracts.dart';
import 'package:uuid/uuid.dart';

/// A Cloudflare or browser verification challenge waiting for a remote web
/// user to complete it.
final class PendingBrowserChallenge {
  PendingBrowserChallenge({
    required this.id,
    required this.sourceId,
    required this.url,
    required this.userAgent,
    required this.createdAt,
    required this.expiresAt,
    this.vncUrl,
  });

  final String id;
  final String sourceId;
  final String? url;
  final String? userAgent;
  final DateTime createdAt;
  final DateTime expiresAt;

  /// Optional live noVNC URL exposing the container's Xvfb WebKitGTK window
  /// so the user can click through Cloudflare from the server's own IP.
  final String? vncUrl;

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'sourceId': sourceId,
    if (url != null) 'url': url,
    if (userAgent != null) 'userAgent': userAgent,
    'createdAt': createdAt.toUtc().toIso8601String(),
    'expiresAt': expiresAt.toUtc().toIso8601String(),
    if (vncUrl != null) 'vncUrl': vncUrl,
  };
}

/// Resolution submitted by a web client for a [PendingBrowserChallenge].
final class ChallengeResolution {
  const ChallengeResolution({
    this.cookies = const <BrowserCookie>[],
    this.userAgent,
    this.cancelled = false,
  });

  /// Cookies extracted from the user's browser (e.g. `cf_clearance`) to inject
  /// into the server's active [BrowserSession].
  final List<BrowserCookie> cookies;

  /// User-Agent string used when solving the challenge (Cloudflare binds
  /// `cf_clearance` to the solving User-Agent).
  final String? userAgent;

  /// If `true`, cancels the pending interaction instead of completing it.
  final bool cancelled;
}

/// [BrowserPort] decorator that bridges `showForInteraction` (Cloudflare
/// challenges and Paperback `executeInWebView` prompts) to remote web clients.
///
/// Supports two ways to complete a challenge:
/// 1. **Cookie / User-Agent handoff:** client submits `cf_clearance` cookies
///    and `User-Agent` to [resolveChallenge]; the bridge injects them into the
///    underlying [BrowserSession] and completes `showForInteraction`.
/// 2. **Live remote WebView (Docker noVNC/Xvfb):** when [inner] runs with
///    visible windows inside Xvfb + noVNC ([vncUrl] set), the user can solve
///    directly inside the container's WebKitGTK window (same IP as the server)
///    and `CloudflareSolver` settles automatically.
final class ServerChallengeBrowserPort implements BrowserPort {
  ServerChallengeBrowserPort({
    required this.inner,
    required this.onChallengeOpened,
    required this.onChallengeClosed,
    this.vncUrl,
  });

  final BrowserPort inner;
  final void Function(PendingBrowserChallenge challenge) onChallengeOpened;
  final void Function(String challengeId) onChallengeClosed;
  final String? vncUrl;

  final Uuid _uuid = const Uuid();
  final Map<String, _ActiveChallenge> _active = <String, _ActiveChallenge>{};

  /// Currently pending challenges for this conversion.
  List<PendingBrowserChallenge> get pendingChallenges => <PendingBrowserChallenge>[
    for (final _ActiveChallenge c in _active.values) c.info,
  ];

  /// Resolves a pending challenge from a web client request. Returns `true` if
  /// the challenge existed and was settled.
  Future<bool> resolveChallenge(
    String challengeId,
    ChallengeResolution resolution,
  ) async {
    final _ActiveChallenge? active = _active.remove(challengeId);
    if (active == null) return false;
    onChallengeClosed(challengeId);

    if (resolution.cancelled) {
      if (!active.completer.isCompleted) {
        active.completer.complete(
          const BrowserCancelled<void>('Challenge cancelled by user'),
        );
      }
      return true;
    }

    if (resolution.userAgent != null && resolution.userAgent!.isNotEmpty) {
      await active.session.setUserAgent(resolution.userAgent!);
    }
    final Uri? targetUrl = active.lastUrl;
    if (targetUrl != null && (targetUrl.scheme == 'http' || targetUrl.scheme == 'https')) {
      for (final BrowserCookie cookie in resolution.cookies) {
        await active.session.setCookie(targetUrl, cookie);
      }
    }
    if (!active.completer.isCompleted) {
      active.completer.complete(const BrowserCompleted<void>(null));
    }
    return true;
  }

  /// Cancels any still-pending challenges (e.g. when the job ends).
  void cancelAll(String reason) {
    final List<String> ids = _active.keys.toList();
    for (final id in ids) {
      final _ActiveChallenge? active = _active.remove(id);
      if (active != null && !active.completer.isCompleted) {
        active.completer.complete(BrowserCancelled<void>(reason));
      }
      onChallengeClosed(id);
    }
  }

  @override
  Future<BrowserOutcome<BrowserSession>> openSession(
    BrowserSessionRequest request, {
    CancellationToken? cancel,
  }) async {
    final BrowserOutcome<BrowserSession> opened = await inner.openSession(
      request,
      cancel: cancel,
    );
    return switch (opened) {
      BrowserCompleted<BrowserSession>(:final BrowserSession value) => BrowserCompleted<BrowserSession>(
        _ServerChallengeSession(this, value, initialUserAgent: request.userAgent),
      ),
      BrowserCancelled<BrowserSession>(:final String reason) => BrowserCancelled<BrowserSession>(reason),
      BrowserCapabilityUnavailable<BrowserSession>(
        :final String operation,
        :final String reason,
      ) =>
        BrowserCapabilityUnavailable<BrowserSession>(operation, reason),
      BrowserNavigationFailed<BrowserSession>(
        :final Uri url,
        :final String reason,
      ) =>
        BrowserNavigationFailed<BrowserSession>(url, reason),
      BrowserInteractionRequired<BrowserSession>(:final String reason) => BrowserInteractionRequired<BrowserSession>(
        reason,
      ),
      BrowserScriptError<BrowserSession>(:final String message) => BrowserScriptError<BrowserSession>(message),
    };
  }

  @override
  Future<void> fence(int validFrom) => inner.fence(validFrom);

  @override
  Future<BrowserOutcome<void>> wipeAllSourceData() => inner.wipeAllSourceData();

  Future<BrowserOutcome<void>> _awaitInteraction(
    _ServerChallengeSession session, {
    required Duration timeout,
    CancellationToken? cancel,
  }) async {
    if (cancel?.isCancelled ?? false) {
      return BrowserCancelled<void>(cancel!.reason ?? 'Cancelled');
    }
    final String id = _uuid.v4();
    final DateTime now = DateTime.now().toUtc();
    final info = PendingBrowserChallenge(
      id: id,
      sourceId: session.source.sourceId,
      url: session._lastUrl?.toString(),
      userAgent: session._userAgent,
      createdAt: now,
      expiresAt: now.add(timeout),
      vncUrl: vncUrl,
    );
    final completer = Completer<BrowserOutcome<void>>();
    _active[id] = _ActiveChallenge(
      info: info,
      session: session._inner,
      lastUrl: session._lastUrl,
      completer: completer,
    );
    onChallengeOpened(info);

    // If a live remote VNC view is configured, also show the underlying
    // WebView window so the user can solve directly inside Xvfb/noVNC.
    if (vncUrl != null) {
      unawaited(
        session._inner.showForInteraction(timeout: timeout, cancel: cancel).then((BrowserOutcome<void> outcome) {
          if (!completer.isCompleted && outcome is! BrowserInteractionRequired<void>) {
            completer.complete(outcome);
          }
        }),
      );
    }

    final timer = Timer(timeout, () {
      if (!completer.isCompleted) {
        completer.complete(
          BrowserInteractionRequired<void>(
            'Cloudflare/browser verification timed out after $timeout',
          ),
        );
      }
    });

    if (cancel != null) {
      unawaited(
        cancel.whenCancelled.then((_) {
          if (!completer.isCompleted) {
            completer.complete(
              BrowserCancelled<void>(cancel.reason ?? 'Cancelled'),
            );
          }
        }),
      );
    }

    try {
      return await completer.future;
    } finally {
      timer.cancel();
      if (_active.remove(id) != null) {
        onChallengeClosed(id);
      }
    }
  }
}

final class _ActiveChallenge {
  _ActiveChallenge({
    required this.info,
    required this.session,
    required this.lastUrl,
    required this.completer,
  });

  final PendingBrowserChallenge info;
  final BrowserSession session;
  final Uri? lastUrl;
  final Completer<BrowserOutcome<void>> completer;
}

final class _ServerChallengeSession implements BrowserSession {
  _ServerChallengeSession(
    this._port,
    this._inner, {
    String? initialUserAgent,
  }) : _userAgent = initialUserAgent;

  final ServerChallengeBrowserPort _port;
  final BrowserSession _inner;
  Uri? _lastUrl;
  String? _userAgent;

  @override
  String get id => _inner.id;

  @override
  SourceIdentity get source => _inner.source;

  @override
  int get generation => _inner.generation;

  @override
  Future<BrowserOutcome<BrowserPage>> loadUrl(
    Uri url, {
    Map<String, String> headers = const <String, String>{},
    CancellationToken? cancel,
  }) async {
    _lastUrl = url;
    final BrowserOutcome<BrowserPage> res = await _inner.loadUrl(
      url,
      headers: headers,
      cancel: cancel,
    );
    if (res is BrowserCompleted<BrowserPage>) {
      _lastUrl = res.value.finalUrl;
    }
    return res;
  }

  @override
  Future<BrowserOutcome<BrowserPage>> loadData(
    String html, {
    required Uri baseUrl,
    CancellationToken? cancel,
  }) {
    _lastUrl = baseUrl;
    return _inner.loadData(html, baseUrl: baseUrl, cancel: cancel);
  }

  @override
  Future<BrowserOutcome<String>> evaluate(
    String script, {
    CancellationToken? cancel,
  }) => _inner.evaluate(script, cancel: cancel);

  @override
  Future<BrowserOutcome<void>> setMessageHandler(
    String name,
    void Function(String message)? handler,
  ) => _inner.setMessageHandler(name, handler);

  @override
  Future<BrowserOutcome<List<BrowserCookie>>> getCookies(
    Uri url, {
    CancellationToken? cancel,
  }) => _inner.getCookies(url, cancel: cancel);

  @override
  Future<BrowserOutcome<void>> setCookie(
    Uri url,
    BrowserCookie cookie, {
    CancellationToken? cancel,
  }) => _inner.setCookie(url, cookie, cancel: cancel);

  @override
  Future<BrowserOutcome<void>> setUserAgent(
    String userAgent, {
    CancellationToken? cancel,
  }) {
    _userAgent = userAgent;
    return _inner.setUserAgent(userAgent, cancel: cancel);
  }

  @override
  Future<BrowserOutcome<void>> showForInteraction({
    required Duration timeout,
    CancellationToken? cancel,
  }) => _port._awaitInteraction(this, timeout: timeout, cancel: cancel);

  @override
  Future<BrowserOutcome<void>> close() => _inner.close();
}
