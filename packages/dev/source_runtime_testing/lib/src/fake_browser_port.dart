import 'dart:async';
import 'dart:convert';

import 'package:source_runtime/source_runtime.dart';

/// A page the fake serves.
final class FakeWebPage {
  const FakeWebPage({
    this.html = '<html><head><title>fake</title></head></html>',
    this.redirectTo,
    this.status = 200,
    this.frames = const <Uri>[],
    this.cookies = const <BrowserCookie>[],
  });

  final String html;
  final List<BrowserCookie> cookies;
  final List<Uri> frames;
  final Uri? redirectTo;
  final int status;

  String get title => RegExp('<title>(.*?)</title>', dotAll: true).firstMatch(html)?.group(1) ?? '';
}

/// Resolves a URL to a fake page, or `null` for a navigation failure.
typedef FakePageResolver = FakeWebPage? Function(Uri url);

/// Browser storage that outlives a [FakeBrowserPort] instance, the way a
/// platform's persistent WebView store survives a killed helper process.
final class FakeBrowserStore {
  final Map<String, Map<String, BrowserCookie>> _cookies = <String, Map<String, BrowserCookie>>{};
  final Map<String, Map<String, String>> _webStorage = <String, Map<String, String>>{};

  /// When true, deleting a source's data cannot be confirmed.
  bool failDeletes = false;

  static String keyOf(SourceIdentity source) => '${source.ecosystem}/${source.packageId}/${source.sourceId}';

  Map<String, BrowserCookie> cookiesFor(String key) => _cookies.putIfAbsent(key, () => <String, BrowserCookie>{});

  Map<String, String> storageFor(String key) => _webStorage.putIfAbsent(key, () => <String, String>{});

  bool get isEmpty =>
      _cookies.values.every((Map<String, BrowserCookie> c) => c.isEmpty) &&
      _webStorage.values.every((Map<String, String> s) => s.isEmpty);

  bool delete(String key) {
    if (failDeletes) return false;
    _cookies.remove(key);
    _webStorage.remove(key);
    return true;
  }

  bool deleteAll() {
    if (failDeletes) return false;
    _cookies.clear();
    _webStorage.clear();
    return true;
  }
}

/// In-memory [BrowserPort] for tests.
class FakeBrowserPort implements BrowserPort {
  FakeBrowserPort({
    FakePageResolver? pages,
    FakeBrowserStore? store,
    this.wipeOnStart = true,
    this.hasDisplay = false,
    this.userClosesInteraction = true,
    this.reportScriptErrors = true,
  }) : _pages = pages ?? ((_) => null),
       store = store ?? FakeBrowserStore() {
    if (wipeOnStart) this.store.deleteAll();
  }

  final FakePageResolver _pages;
  final FakeBrowserStore store;
  final bool wipeOnStart;
  final bool hasDisplay;
  final bool userClosesInteraction;
  final bool reportScriptErrors;

  int get shownInteractions =>
      _sessions.fold(0, (int n, FakeBrowserSession s) => n + s._shows.where((c) => !c.isCompleted).length);

  void closeInteraction() {
    for (final FakeBrowserSession s in _sessions) {
      s._endShows(const BrowserCompleted<void>(null));
    }
  }

  int _fencedBelow = 0;
  int _sessionCounter = 0;
  final Set<FakeBrowserSession> _sessions = <FakeBrowserSession>{};
  final List<Completer<void>> _held = <Completer<void>>[];

  static String heldScript(String resultJson) => '/*held*/$resultJson';

  static String postMessageScript(String name, String message) => BrowserMessageChannel.postScript(name, message);

  static String frameScript(Uri frame, String script) => '/*frame*/${jsonEncode(<String>[frame.toString(), script])}';

  void releaseHeld() {
    for (final Completer<void> c in _held) {
      if (!c.isCompleted) c.complete();
    }
    _held.clear();
  }

  int get openSessions => _sessions.length;

  @override
  Future<BrowserOutcome<void>> wipeAllSourceData() async => store.deleteAll()
      ? const BrowserCompleted<void>(null)
      : const BrowserCapabilityUnavailable<void>('wipeAllSourceData', 'Could not confirm deletion');

  @override
  Future<BrowserOutcome<BrowserSession>> openSession(BrowserSessionRequest request, {CancellationToken? cancel}) async {
    if (cancel?.isCancelled ?? false) return const BrowserCancelled<BrowserSession>('cancelled');
    if (request.generation < _fencedBelow) {
      return BrowserCancelled<BrowserSession>('Generation ${request.generation} is fenced');
    }
    final session = FakeBrowserSession._(this, 'fake-${++_sessionCounter}', request);
    _sessions.add(session);
    return BrowserCompleted<BrowserSession>(session);
  }

  @override
  Future<void> fence(int generation) async {
    if (generation <= _fencedBelow) return;
    _fencedBelow = generation;
    for (final FakeBrowserSession s in _sessions.toList()) {
      if (s.generation < generation) s._fence();
    }
  }
}

/// A session of [FakeBrowserPort].
class FakeBrowserSession implements BrowserSession {
  FakeBrowserSession._(this._port, this.id, BrowserSessionRequest request)
    : source = request.source,
      generation = request.generation,
      _userAgent = request.userAgent ?? 'FakeBrowser/1.0';

  final FakeBrowserPort _port;

  @override
  final String id;

  @override
  final SourceIdentity source;

  @override
  final int generation;

  String _userAgent;
  Uri _current = Uri.parse('about:blank');
  FakeWebPage _page = const FakeWebPage(html: '');
  bool _closed = false;
  bool _fenced = false;
  final Map<String, void Function(String message)> _handlers = <String, void Function(String message)>{};
  final Set<Completer<BrowserOutcome<String>>> _pending = <Completer<BrowserOutcome<String>>>{};
  final Set<Completer<BrowserOutcome<void>>> _shows = <Completer<BrowserOutcome<void>>>{};
  final Map<String, String> _globals = <String, String>{};

  String get _key => FakeBrowserStore.keyOf(source);

  BrowserCancelled<T>? _dead<T>(CancellationToken? cancel) {
    if (_fenced) return BrowserCancelled<T>('Generation $generation is fenced');
    if (_closed) return BrowserCancelled<T>('Session closed');
    if (cancel?.isCancelled ?? false) return BrowserCancelled<T>(cancel!.reason ?? 'cancelled');
    return null;
  }

  bool get _alive => !_fenced && !_closed;

  void _fence() {
    _fenced = true;
    for (final Completer<BrowserOutcome<String>> c in _pending) {
      if (!c.isCompleted) c.complete(BrowserCancelled<String>('Generation $generation is fenced'));
    }
    _pending.clear();
    _endShows(BrowserCancelled<void>('Generation $generation is fenced'));
  }

  void _endShows(BrowserOutcome<void> outcome) {
    for (final Completer<BrowserOutcome<void>> c in _shows) {
      if (!c.isCompleted) c.complete(outcome);
    }
    _shows.clear();
  }

  void _enterDocument(Uri url, FakeWebPage page) {
    _current = url;
    _page = page;
    _globals.clear();
  }

  @override
  Future<BrowserOutcome<BrowserPage>> loadUrl(
    Uri url, {
    Map<String, String> headers = const <String, String>{},
    CancellationToken? cancel,
  }) async {
    final BrowserCancelled<BrowserPage>? dead = _dead(cancel);
    if (dead != null) return dead;
    var target = url;
    for (var hop = 0; hop < 10; hop++) {
      final BrowserCapabilityUnavailable<BrowserPage>? rejected = BrowserUrlPolicy.checkNavigation<BrowserPage>(
        target,
        hop == 0 ? 'loadUrl' : 'redirect',
      );
      if (rejected != null) return rejected;
      if (BrowserUrlPolicy.isAboutBlank(target)) {
        _enterDocument(target, const FakeWebPage(html: ''));
        return BrowserCompleted<BrowserPage>(BrowserPage(finalUrl: target));
      }
      final FakeWebPage? page = _port._pages(target);
      if (page == null) return BrowserNavigationFailed<BrowserPage>(target, 'No such page');
      if (_alive) {
        final Map<String, BrowserCookie> jar = _port.store.cookiesFor(_key);
        for (final BrowserCookie c in page.cookies) {
          jar[c.name] = c;
        }
      }
      final Uri? next = page.redirectTo;
      if (next == null) {
        _enterDocument(target, page);
        return BrowserCompleted<BrowserPage>(BrowserPage(finalUrl: target, statusCode: page.status));
      }
      target = next;
    }
    return BrowserNavigationFailed<BrowserPage>(url, 'Too many redirects');
  }

  @override
  Future<BrowserOutcome<BrowserPage>> loadData(String html, {required Uri baseUrl, CancellationToken? cancel}) async {
    final BrowserCancelled<BrowserPage>? dead = _dead(cancel);
    if (dead != null) return dead;
    final BrowserCapabilityUnavailable<BrowserPage>? rejected = BrowserUrlPolicy.checkBaseUrl<BrowserPage>(
      baseUrl,
      'loadData',
    );
    if (rejected != null) return rejected;
    _enterDocument(baseUrl, FakeWebPage(html: html));
    return BrowserCompleted<BrowserPage>(BrowserPage(finalUrl: baseUrl));
  }

  @override
  Future<BrowserOutcome<String>> evaluate(String script, {CancellationToken? cancel}) async {
    final BrowserCancelled<String>? dead = _dead(cancel);
    if (dead != null) return dead;
    final String s = script.trim();
    if (s.startsWith('/*held*/')) return _held(s.substring(8), cancel);
    if (s.startsWith('/*frame*/')) {
      final args = jsonDecode(s.substring(9)) as List<Object?>;
      final Uri frame = Uri.parse(args[0]! as String);
      if (_page.frames.contains(frame)) _post((args[1]! as String).trim(), origin: frame);
      return const BrowserCompleted<String>('null');
    }
    final RegExpMatch? thrown = _throwPattern.firstMatch(s) ?? _rejectedPattern.firstMatch(s);
    if (thrown != null) {
      return _port.reportScriptErrors
          ? BrowserScriptError<String>('Error: ${jsonDecode(thrown[1]!)}')
          : const BrowserCompleted<String>('null');
    }
    final RegExpMatch? resolved = _resolvedPattern.firstMatch(s);
    if (resolved != null) return BrowserCompleted<String>(_json(resolved[1]!));
    final RegExpMatch? delayed = _delayedPattern.firstMatch(s);
    if (delayed != null) {
      await Future<void>.delayed(Duration(milliseconds: int.parse(delayed[2]!)));
      return _dead(cancel) ?? BrowserCompleted<String>(_json(delayed[1]!));
    }
    final String? ran = _runIn(s, frame: _current, top: true);
    if (ran != null) return BrowserCompleted<String>(ran);
    return BrowserCompleted<String>(_interpret(s));
  }

  static String _json(String literal) => literal.trim() == 'undefined' ? 'null' : jsonEncode(jsonDecode(literal));

  static final RegExp _postPattern = RegExp(r'^(?:window\.)?([A-Za-z_$][A-Za-z0-9_$]*)\.postMessage\((.*)\);?$');
  static final RegExp _throwPattern = RegExp(r'^throw\s+new\s+Error\(\s*("(?:[^"\\]|\\.)*")\s*\);?$');
  static final RegExp _resolvedPattern = RegExp(r'^Promise\.resolve\((.*)\);?$');
  static final RegExp _rejectedPattern = RegExp(r'^Promise\.reject\(new Error\(("(?:[^"\\]|\\.)*")\)\);?$');
  static final RegExp _delayedPattern = RegExp(
    r'^new Promise\(function\(r\)\{setTimeout\(function\(\)\{r\((.*)\);\},(\d+)\);\}\);?$',
  );
  static final RegExp _setGlobal = RegExp(r'^window\.([A-Za-z_$][A-Za-z0-9_$]*)\s*=\s*(.+?);?$');
  static final RegExp _getGlobal = RegExp(r'^window\.([A-Za-z_$][A-Za-z0-9_$]*);?$');

  String? _runIn(String script, {required Uri frame, required bool top}) {
    final String s = script.trim();
    if (_post(s, origin: frame)) return 'null';
    final RegExpMatch? set = _setGlobal.firstMatch(s);
    if (set != null) {
      try {
        final String value = jsonEncode(jsonDecode(set[2]!));
        if (top) _globals[set[1]!] = value;
        return value;
      } on FormatException {
        return null;
      }
    }
    final RegExpMatch? get = _getGlobal.firstMatch(s);
    if (get != null && top) return _globals[get[1]!] ?? 'null';
    return null;
  }

  bool _post(String script, {required Uri origin}) {
    final RegExpMatch? match = _postPattern.firstMatch(script);
    if (match == null) return false;
    final String argument = match[2]!.trim();
    Object? message;
    if (argument == 'location.href') {
      message = origin.toString();
    } else {
      try {
        message = jsonDecode(argument);
      } on FormatException {
        message = null;
      }
    }
    _deliver(match[1]!, message, origin: origin);
    return true;
  }

  void _deliver(String channel, Object? message, {required Uri origin}) {
    final void Function(String message)? handler = _handlers[channel];
    if (handler == null ||
        message is! String ||
        !BrowserMessageChannel.accepts(documentUrl: _current, frameOrigin: origin)) {
      return;
    }
    final int generationAtPost = generation;
    scheduleMicrotask(() {
      if (_alive && generationAtPost == generation && identical(_handlers[channel], handler)) handler(message);
    });
  }

  Future<BrowserOutcome<String>> _held(String resultJson, CancellationToken? cancel) async {
    final completer = Completer<BrowserOutcome<String>>();
    _pending.add(completer);
    final release = Completer<void>();
    _port._held.add(release);
    unawaited(
      release.future.then((_) {
        if (!completer.isCompleted && _alive) completer.complete(BrowserCompleted<String>(resultJson));
      }),
    );
    if (cancel != null) {
      unawaited(
        cancel.whenCancelled.then((_) {
          if (!completer.isCompleted) completer.complete(BrowserCancelled<String>(cancel.reason ?? 'cancelled'));
        }),
      );
    }
    final BrowserOutcome<String> outcome = await completer.future;
    _pending.remove(completer);
    return outcome;
  }

  String _interpret(String s) {
    final Map<String, BrowserCookie> cookies = _port.store.cookiesFor(_key);
    final Map<String, String> storage = _port.store.storageFor(_key);
    if (RegExp(r'^1\s*\+\s*1;?$').hasMatch(s)) return '2';
    if (RegExp(r'^document\.title;?$').hasMatch(s)) return jsonEncode(_page.title);
    if (RegExp(r'^document\.cookie;?$').hasMatch(s)) {
      final String host = _current.host;
      return jsonEncode(
        cookies.values
            .where((BrowserCookie c) => c.matches(host))
            .map((BrowserCookie c) => '${c.name}=${c.value}')
            .join('; '),
      );
    }
    final RegExpMatch? setCookie = RegExp(
      r'''^document\.cookie\s*=\s*["']([^=;"']+)=([^;"']*)[^"']*["'];?$''',
    ).firstMatch(s);
    if (setCookie != null) {
      cookies[setCookie[1]!] = BrowserCookie(name: setCookie[1]!, value: setCookie[2]!, domain: _current.host);
      return jsonEncode('${setCookie[1]}=${setCookie[2]}');
    }
    final RegExpMatch? setItem = RegExp(
      r'''^localStorage\.setItem\(\s*["']([^"']*)["']\s*,\s*["']([^"']*)["']\s*\);?$''',
    ).firstMatch(s);
    if (setItem != null) {
      storage[setItem[1]!] = setItem[2]!;
      return 'null';
    }
    final RegExpMatch? getItem = RegExp(r'''^localStorage\.getItem\(\s*["']([^"']*)["']\s*\);?$''').firstMatch(s);
    if (getItem != null) return jsonEncode(storage[getItem[1]!]);
    if (RegExp(r'^navigator\.userAgent;?$').hasMatch(s)) return jsonEncode(_userAgent);
    return 'null';
  }

  @override
  Future<BrowserOutcome<void>> setMessageHandler(String name, void Function(String message)? handler) async {
    final BrowserCancelled<void>? dead = _dead(null);
    if (dead != null) return dead;
    final BrowserCapabilityUnavailable<void>? invalid = BrowserMessageChannel.checkName<void>(name);
    if (invalid != null) return invalid;
    if (handler == null) {
      _handlers.remove(name);
    } else {
      _handlers[name] = handler;
    }
    return const BrowserCompleted<void>(null);
  }

  @override
  Future<BrowserOutcome<List<BrowserCookie>>> getCookies(Uri url, {CancellationToken? cancel}) async {
    final BrowserCancelled<List<BrowserCookie>>? dead = _dead(cancel);
    if (dead != null) return dead;
    return BrowserCompleted<List<BrowserCookie>>(
      _port.store.cookiesFor(_key).values.where((BrowserCookie c) => c.matches(url.host)).toList(),
    );
  }

  @override
  Future<BrowserOutcome<void>> setCookie(Uri url, BrowserCookie cookie, {CancellationToken? cancel}) async {
    final BrowserCancelled<void>? dead = _dead(cancel);
    if (dead != null) return dead;
    final BrowserCapabilityUnavailable<void>? rejected = BrowserUrlPolicy.checkBaseUrl<void>(url, 'setCookie');
    if (rejected != null) return rejected;
    _port.store.cookiesFor(_key)[cookie.name] = BrowserCookie(
      name: cookie.name,
      value: cookie.value,
      domain: cookie.domain ?? url.host,
      path: cookie.path,
      expires: cookie.expires,
      secure: cookie.secure,
      httpOnly: cookie.httpOnly,
    );
    return const BrowserCompleted<void>(null);
  }

  @override
  Future<BrowserOutcome<void>> setUserAgent(String userAgent, {CancellationToken? cancel}) async {
    final BrowserCancelled<void>? dead = _dead(cancel);
    if (dead != null) return dead;
    _userAgent = userAgent;
    return const BrowserCompleted<void>(null);
  }

  @override
  Future<BrowserOutcome<void>> showForInteraction({required Duration timeout, CancellationToken? cancel}) async {
    final BrowserCancelled<void>? dead = _dead(cancel);
    if (dead != null) return dead;
    if (!_port.hasDisplay) return const BrowserInteractionRequired<void>('No display available for interaction');
    if (_port.userClosesInteraction) return const BrowserCompleted<void>(null);
    final shown = Completer<BrowserOutcome<void>>();
    _shows.add(shown);
    final timer = Timer(timeout, () {
      if (!shown.isCompleted) {
        shown.complete(BrowserInteractionRequired<void>('Interaction not completed within $timeout'));
      }
    });
    if (cancel != null) {
      unawaited(
        cancel.whenCancelled.then((_) {
          if (!shown.isCompleted) shown.complete(BrowserCancelled<void>(cancel.reason ?? 'cancelled'));
        }),
      );
    }
    final BrowserOutcome<void> outcome = await shown.future;
    timer.cancel();
    _shows.remove(shown);
    return outcome;
  }

  @override
  Future<BrowserOutcome<void>> close() async {
    if (_closed) return const BrowserCompleted<void>(null);
    _closed = true;
    for (final Completer<BrowserOutcome<String>> c in _pending) {
      if (!c.isCompleted) c.complete(const BrowserCancelled<String>('Session closed'));
    }
    _pending.clear();
    _endShows(const BrowserCancelled<void>('Session closed'));
    _port._sessions.remove(this);
    return _port.store.delete(_key)
        ? const BrowserCompleted<void>(null)
        : const BrowserCapabilityUnavailable<void>('close', 'Could not confirm deletion of browser storage');
  }
}
