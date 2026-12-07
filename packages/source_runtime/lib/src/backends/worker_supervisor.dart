/// Desktop worker supervision (KTD1, KTD4, KTD9).
///
/// One [WorkerSupervisor] owns one worker process at a time (the shared JVM
/// worker) and speaks protocol v1 to it.
library;

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:source_runtime/src/backends/artifact_cache.dart';
import 'package:source_runtime/src/backends/protocol.dart';
import 'package:source_runtime/src/backends/redaction.dart';
import 'package:source_runtime/src/backends/worker_call.dart';
import 'package:source_runtime/src/backends/worker_process.dart';
import 'package:source_runtime/src/backends/worker_types.dart';
import 'package:source_runtime/src/contracts/background_gate.dart';
import 'package:source_runtime/src/contracts/cancellation.dart';
import 'package:source_runtime/src/contracts/identity.dart';
import 'package:source_runtime/src/contracts/outcome.dart';

/// Supervises one worker process speaking protocol v1.
///
/// - One call runs at a time per package; different packages run
///   concurrently up to [SupervisorLimits.maxConcurrentPackages].
/// - A deadline (from dispatch) first sends a cooperative `cancel`; if the
///   operation has not settled after [SupervisorLimits.cancelGrace], the
///   worker is killed and restarted. That operation fails with
///   [TimeoutFailure] and is never retried. Other packages' in-flight
///   operations are re-queued once (recorded as [OperationRequeuedEvent]); a
///   second interruption fails them with [WorkerRestartedFailure].
/// - A restart fences the generation, re-verifies and reloads every package
///   before draining the queue.
/// - Protocol violations fail the session visibly: the worker is killed and
///   every pending call fails with [ProtocolViolationFailure].
/// - Worker stderr is redacted line by line before reaching the log sink.
class WorkerSupervisor {
  WorkerSupervisor({
    required this.spec,
    required SupervisorLimitsPolicy limits,
    WorkerLauncher? launcher,
    this.onReverseRequest,
    void Function(String line)? onLog,
    Redactor? redactor,
    this.onGenerationFenced,
    this.gate,
  }) : limitsPolicy = limits,
       _limits = limits is SupervisorLimits ? limits : null,
       _launcher = launcher ?? launchWorkerProcess,
       _onLog = onLog ?? _discardLog,
       redactor = redactor ?? Redactor();

  final WorkerSpec spec;

  /// Where the limits come from: fixed by the caller, or adopted from the
  /// worker's handshake with caller precedence.
  final SupervisorLimitsPolicy limitsPolicy;
  SupervisorLimits? _limits;

  /// The effective limits. Fixed limits are available at once; adopted
  /// limits once a handshake has completed (re-resolved on every restart).
  SupervisorLimits? get limits => _limits;
  final WorkerLauncher _launcher;
  final ReverseRequestHandler? onReverseRequest;
  final void Function(String line) _onLog;

  /// Redacts stderr; session secrets are registered on package load.
  final Redactor redactor;

  /// Called whenever a generation ends, with the first generation that is
  /// still valid: after a restart that is the new generation; after a failed
  /// session or [close] it is one past the last, so every generation is
  /// fenced. Browser sessions of fenced generations close in response.
  final FutureOr<void> Function(int generation)? onGenerationFenced;

  /// The app-lifecycle gate (KTD18), or `null` where none applies (the CLI).
  ///
  /// While backgrounded, `search` and `details` are refused and those in
  /// flight answer `cancelled: app-backgrounded` at once (a cooperative
  /// cancel goes to the worker and its late reply is discarded).
  /// `artifact.prepare`, `package.load` and `settings.update` are refused
  /// when new but finish once sent: interrupting them would leave the worker
  /// holding state the supervisor does not track. Cleanup (`dispose`,
  /// `package.unload`) and the supervisor's own control calls (restart
  /// rehydration, handshake, shutdown) are never gated.
  final BackgroundGate? gate;

  static void _discardLog(String _) {}

  /// Operations behind [gate], and whether backgrounding interrupts them in
  /// flight. Any other operation is never gated.
  static final Map<String, bool> _gatedOps = <String, bool>{
    WorkerOperation.search.wire: true,
    WorkerOperation.details.wire: true,
    WorkerOperation.artifactPrepare.wire: false,
    WorkerOperation.packageLoad.wire: false,
    WorkerOperation.settingsUpdate.wire: false,
  };

  WorkerState _state = WorkerState.idle;
  int _generation = 0;
  int _counter = 0;
  WorkerProcess? _process;
  StreamSubscription<ProtocolFrame>? _frames;
  Future<WorkerProcess>? _launching;
  Future<SourceOutcome<HandshakeResponse>>? _startFuture;
  HandshakeResponse? _handshake;
  int _fencedThrough = 0;
  Future<void>? _closeFuture;
  Future<void>? _restartFuture;
  bool _closing = false;
  SourceFailure? _failure;

  final Set<WorkerProcess> _live = <WorkerProcess>{};
  final List<Future<void>> _drains = <Future<void>>[];
  final Map<String, WorkerCall> _inFlight = <String, WorkerCall>{};
  final PackageCallQueue _queue = PackageCallQueue();
  final Map<String, WorkerPackage> _packages = <String, WorkerPackage>{};
  final List<SupervisorEvent> _events = <SupervisorEvent>[];

  WorkerState get state => _state;

  /// Current session generation; increments on every (re)start.
  int get generation => _generation;

  /// PID of the current worker process, if any.
  int? get pid => _process?.pid;

  /// Report events, in order.
  List<SupervisorEvent> get events => List<SupervisorEvent>.unmodifiable(_events);

  /// Packages currently hosted.
  Iterable<String> get packageIds => _packages.keys;

  /// Current settings of a hosted package, or `null` if it is not loaded.
  /// Restarts reload the package with these settings.
  SettingsSnapshot? settingsOf(String packageId) => _packages[packageId]?.settings;

  /// Binding of the artifact a hosted package was loaded from, or `null` if
  /// it is not loaded (for example to build its sources' identities).
  ArtifactBinding? artifactOf(String packageId) => _packages[packageId]?.artifact.binding;

  /// The current worker's handshake reply, once started.
  HandshakeResponse? get handshake => _handshake;

  /// Starts the worker and performs the handshake. Idempotent.
  Future<SourceOutcome<HandshakeResponse>> start() => _startFuture ??= _startInternal();

  Future<SourceOutcome<HandshakeResponse>> _startInternal() async {
    if (_closing) return const SourceFailed<HandshakeResponse>(RuntimeUnavailableFailure('Runtime closed'));
    _state = WorkerState.starting;
    _generation++;
    final SourceOutcome<HandshakeResponse> result = await _spawn();
    if (result is SourceFailed<HandshakeResponse>) {
      await _fail(result.failure);
      return result;
    }
    _state = WorkerState.ready;
    _pump();
    return result;
  }

  /// Loads [package] into the worker, serialised with that package's other
  /// calls. On success the package is reloaded after every restart.
  Future<SourceOutcome<PackageLoadResponse>> loadPackage(WorkerPackage package, {CancellationToken? cancel}) async {
    final SourceOutcome<HandshakeResponse> started = await start();
    if (started case SourceFailed<HandshakeResponse>(:final SourceFailure failure)) {
      return SourceFailed<PackageLoadResponse>(failure);
    }
    final PackageLoadRequest request;
    try {
      request = await _loadRequest(package);
    } on ArtifactIntegrityException catch (e) {
      // The staged bytes no longer match the digest trust admitted.
      return SourceFailed<PackageLoadResponse>(TrustFailure(TrustFailureReason.changed, e.message));
    }
    final SourceOutcome<PackageLoadResponse> outcome = await send(package.packageId, request, cancel: cancel);
    if (outcome is SourceSuccess<PackageLoadResponse>) _packages[package.packageId] = package;
    return outcome;
  }

  /// Unloads a hosted package. On success it is no longer reloaded after a
  /// restart. Calls of the package queued behind the unload still run; the
  /// worker answers them with an error once the package is gone.
  Future<SourceOutcome<EmptyPayload>> unloadPackage(String packageId, {CancellationToken? cancel}) async {
    if (!_packages.containsKey(packageId)) {
      return SourceFailed<EmptyPayload>(StaleReferenceFailure('Package $packageId is not loaded'));
    }
    final SourceOutcome<EmptyPayload> outcome = await send(packageId, const PackageUnloadRequest(), cancel: cancel);
    if (outcome is SourceSuccess<EmptyPayload>) _packages.remove(packageId);
    return outcome;
  }

  /// Replaces a hosted package's settings, serialised with its other calls.
  /// On success later restarts reload the package with [settings]; on
  /// failure the previous settings stay in effect.
  Future<SourceOutcome<EmptyPayload>> updateSettings(
    String packageId,
    SettingsSnapshot settings, {
    CancellationToken? cancel,
  }) async {
    if (!_packages.containsKey(packageId)) {
      return SourceFailed<EmptyPayload>(StaleReferenceFailure('Package $packageId is not loaded'));
    }
    settings.allSecretValues.forEach(redactor.addSecret);
    final SourceOutcome<EmptyPayload> outcome = await send(
      packageId,
      SettingsUpdateRequest(settings: SettingsPayload.fromSnapshot(settings)),
      cancel: cancel,
    );
    final WorkerPackage? current = _packages[packageId];
    if (outcome is SourceSuccess<EmptyPayload> && current != null) {
      _packages[packageId] = current.withSettings(settings);
    }
    return outcome;
  }

  /// Prepares [input] for loading (`artifact.prepare`, KTD5) and admits the
  /// result to [cache].
  ///
  /// The worker verifies the artifact's signature against [trust], the
  /// stored trust anchor, and writes the converted or verified bytes to a
  /// private staging path this method chooses. The package need not be
  /// loaded. The output is then re-hashed here: a digest that differs from
  /// the worker's report fails as [ArtifactIncompatibleFailure], and the
  /// bytes are admitted under an [ArtifactProfile] built from the reply's
  /// producer and converter version plus [hostCompatibility]. [verifier]
  /// runs on the admitted bytes like any other cache admission.
  ///
  /// Fails without contacting the worker when [trust] holds no signer.
  Future<SourceOutcome<ArtifactLease>> prepareArtifact({
    required String packageId,
    required ArtifactLease input,
    required ArtifactTrustAnchor trust,
    required ArtifactCache cache,
    required String hostCompatibility,
    ArtifactVerifier? verifier,
    CancellationToken? cancel,
  }) async {
    if (trust.signerFingerprints.isEmpty) {
      return SourceFailed<ArtifactLease>(
        TrustFailure(
          TrustFailureReason.firstSeen,
          'No trusted signer is stored for $packageId; approve its repository first',
        ),
      );
    }
    final SourceOutcome<HandshakeResponse> started = await start();
    if (started case SourceFailed<HandshakeResponse>(:final SourceFailure failure)) {
      return SourceFailed<ArtifactLease>(failure);
    }
    final String inputPath;
    try {
      inputPath = await input.verifiedPath();
    } on ArtifactIntegrityException catch (e) {
      // The staged bytes no longer match the digest trust admitted.
      return SourceFailed<ArtifactLease>(TrustFailure(TrustFailureReason.changed, e.message));
    }
    final Directory staging = await cache.createScratchDirectory();
    try {
      final String outputPath = p.join(staging.path, 'prepared.bin');
      final SourceOutcome<ArtifactPrepareResponse> prepared = await send(
        packageId,
        ArtifactPrepareRequest(
          artifact: input.binding,
          inputPath: inputPath,
          outputPath: outputPath,
          trustedSigners: trust.signerFingerprints,
        ),
        cancel: cancel,
      );
      return switch (prepared) {
        SourceFailed<ArtifactPrepareResponse>(:final SourceFailure failure) => SourceFailed<ArtifactLease>(failure),
        SourceSuccess<ArtifactPrepareResponse>(:final ArtifactPrepareResponse value) => await _admitPrepared(
          File(outputPath),
          value,
          cache,
          hostCompatibility,
          verifier,
        ),
      };
    } finally {
      try {
        await staging.delete(recursive: true);
      } on Object catch (e) {
        _log('[${spec.label}] could not delete prepare staging ${staging.path}: $e');
      }
    }
  }

  Future<SourceOutcome<ArtifactLease>> _admitPrepared(
    File output,
    ArtifactPrepareResponse reply,
    ArtifactCache cache,
    String hostCompatibility,
    ArtifactVerifier? verifier,
  ) async {
    if (!output.existsSync()) {
      return SourceFailed<ArtifactLease>(
        ArtifactIncompatibleFailure('${spec.label} worker reported success but wrote no prepared artifact'),
      );
    }
    final Uint8List bytes = await output.readAsBytes();
    final digest = sha256.convert(bytes).toString();
    if (digest != reply.artifact.sha256) {
      return SourceFailed<ArtifactLease>(
        ArtifactIncompatibleFailure(
          'Prepared artifact digest $digest does not match the reported ${reply.artifact.sha256}',
        ),
      );
    }
    try {
      return SourceSuccess<ArtifactLease>(
        await cache.admit(
          bytes,
          binding: ArtifactBinding(sha256: digest, kind: reply.artifact.kind, version: reply.artifact.version),
          profile: ArtifactProfile(
            producer: reply.producer,
            converterVersion: reply.converterVersion,
            hostCompatibility: hostCompatibility,
          ),
          verifier: verifier ?? _acceptVerified,
        ),
      );
    } on ArtifactIntegrityException catch (e) {
      return SourceFailed<ArtifactLease>(ArtifactIncompatibleFailure(e.message));
    }
  }

  /// The worker already verified the signature against the trust anchor.
  static void _acceptVerified(Uint8List bytes, ArtifactBinding binding) {}

  Future<PackageLoadRequest> _loadRequest(WorkerPackage package) async {
    package.settings.allSecretValues.forEach(redactor.addSecret);
    final String path = await package.artifact.verifiedPath();
    return PackageLoadRequest(
      artifact: package.artifact.binding,
      path: path,
      settings: SettingsPayload.fromSnapshot(package.settings),
    );
  }

  /// Sends a typed [request] for [packageId] (see [call]) and decodes its
  /// reply. A reply that does not match the operation's payload type is a
  /// protocol violation: like a malformed frame, it fails the whole session
  /// (KTD4), because the worker's state can no longer be trusted — for
  /// example it may hold a package the supervisor does not track.
  Future<SourceOutcome<R>> send<R extends ProtocolPayload>(
    String packageId,
    WorkerRequest<R> request, {
    CancellationToken? cancel,
    String? coalesceKey,
    Duration? deadline,
  }) async => _decode(
    request.operation.wire,
    await call(
      packageId,
      request.operation.wire,
      request.toJson(),
      cancel: cancel,
      coalesceKey: coalesceKey,
      deadline: deadline,
    ),
    request.decodeResponse,
  );

  SourceOutcome<R> _decode<R>(
    String op,
    SourceOutcome<Map<String, Object?>> outcome,
    R Function(Map<String, Object?> ok) decode,
  ) {
    switch (outcome) {
      case SourceFailed<Map<String, Object?>>(:final SourceFailure failure):
        return SourceFailed<R>(failure);
      case SourceSuccess<Map<String, Object?>>(:final Map<String, Object?> value):
        try {
          return SourceSuccess<R>(decode(value));
        } on Object catch (e) {
          final SourceFailure failure = _redacted(ProtocolViolationFailure('Malformed $op reply: $e'));
          unawaited(_fail(failure));
          return SourceFailed<R>(failure);
        }
    }
  }

  /// Sends [op] for [packageId] and returns its typed outcome.
  ///
  /// [cancel] abandons the call: queued, it is removed; in flight, a
  /// cooperative cancel is sent and the reply discarded. [coalesceKey]
  /// supersedes queued and in-flight calls of the same package with the same
  /// key (newest query wins) without disturbing the worker. [deadline]
  /// overrides [SupervisorLimits.operationDeadline] (qualification only).
  Future<SourceOutcome<Map<String, Object?>>> call(
    String packageId,
    String op,
    Map<String, Object?> payload, {
    CancellationToken? cancel,
    String? coalesceKey,
    Duration? deadline,
  }) {
    final BackgroundGate? g = gate;
    final bool? interruptible = g == null ? null : _gatedOps[op];
    if (g == null || interruptible == null) {
      return _call(packageId, op, payload, cancel: cancel, coalesceKey: coalesceKey, deadline: deadline);
    }
    return g.run(
      cancel,
      (CancellationToken c) => _call(packageId, op, payload, cancel: c, coalesceKey: coalesceKey, deadline: deadline),
      interruptible: interruptible,
    );
  }

  Future<SourceOutcome<Map<String, Object?>>> _call(
    String packageId,
    String op,
    Map<String, Object?> payload, {
    required CancellationToken? cancel,
    required String? coalesceKey,
    required Duration? deadline,
  }) {
    final SourceFailure? failure = _unavailable();
    if (failure != null) return Future<SourceOutcome<Map<String, Object?>>>.value(SourceFailed(failure));
    final c = WorkerCall(
      packageId: packageId,
      op: op,
      payload: payload,
      deadline: deadline,
      cancel: cancel ?? CancellationToken.none,
      coalesceKey: coalesceKey,
    );
    if (coalesceKey != null) _supersede(packageId, coalesceKey);
    _queue.enqueue(packageId, c);
    if (c.cancel.isCancelled) {
      _onCancel(c);
    } else {
      unawaited(c.cancel.whenCancelled.then((_) => _onCancel(c)));
    }
    if (_state == WorkerState.idle) unawaited(start());
    _pump();
    return c.completer.future;
  }

  /// Sends a supervisor-to-worker event (for example `host.browser.message`)
  /// in [generation]. Dropped if that generation has been fenced.
  void sendEvent(String op, Map<String, Object?> payload, {required int generation}) {
    if (generation != _generation || _state != WorkerState.ready) return;
    _send(
      ProtocolFrame(
        type: FrameType.event,
        id: 'e$generation-${++_counter}',
        generation: generation,
        op: op,
        payload: payload,
      ),
    );
  }

  SourceFailure? _unavailable() {
    if (_closing || _state == WorkerState.closed) return const RuntimeUnavailableFailure('Runtime closed');
    if (_state == WorkerState.failed) return _failure ?? const RuntimeUnavailableFailure('Runtime failed');
    return null;
  }

  void _supersede(String packageId, String key) {
    const superseded = SourceFailed<Map<String, Object?>>(CancelledFailure('Superseded by a newer request'));
    _queue.supersedeQueued(packageId, key, superseded);
    for (final WorkerCall c in _inFlight.values) {
      if (c.packageId == packageId && c.coalesceKey == key && !c.abandoned) {
        c
          ..abandoned = true
          ..answer(superseded);
      }
    }
  }

  void _onCancel(WorkerCall c) {
    if (c.isAnswered) return;
    final String reason = c.cancel.reason ?? 'cancelled';
    if (c.requestId == null) {
      _queue.remove(c);
      c.answer(SourceFailed<Map<String, Object?>>(CancelledFailure(reason)));
      return;
    }
    c
      ..abandoned = true
      ..answer(SourceFailed<Map<String, Object?>>(CancelledFailure(reason)));
    _sendCancel(c);
  }

  void _pump() {
    if (_state != WorkerState.ready) return;
    while (_queue.busyCount < _limits!.maxConcurrentPackages) {
      final WorkerCall? next = _queue.nextReady();
      if (next == null) return;
      _dispatch(next);
    }
  }

  void _dispatch(WorkerCall c) {
    final id = '$_generation-${++_counter}';
    c.requestId = id;
    _inFlight[id] = c;
    if (!c.control && c.packageId != null) _queue.markBusy(c.packageId!);
    final frame = ProtocolFrame(
      type: FrameType.request,
      id: id,
      generation: _generation,
      op: c.op,
      packageId: c.packageId,
      payload: c.payload,
    );
    try {
      _send(frame);
    } on ProtocolException catch (e) {
      _inFlight.remove(id);
      _queue.markIdle(c.packageId);
      c.answer(SourceFailed<Map<String, Object?>>(ProtocolViolationFailure('Request not sent: ${e.message}')));
      scheduleMicrotask(_pump);
      return;
    }
    c.startDeadline(c.deadline ?? _limits!.operationDeadline, () => _onDeadline(c));
  }

  Future<SourceOutcome<R>> _sendControl<R extends ProtocolPayload>(
    WorkerRequest<R> request, {
    String? packageId,
    Duration? deadline,
  }) async {
    final c = WorkerCall(
      packageId: packageId,
      op: request.operation.wire,
      payload: request.toJson(),
      deadline: deadline,
      cancel: CancellationToken.none,
      control: true,
    );
    _dispatch(c);
    return _decode(request.operation.wire, await c.completer.future, request.decodeResponse);
  }

  void _send(ProtocolFrame frame) {
    final WorkerProcess? process = _process;
    if (process == null) return;
    final Uint8List bytes = encodeFrame(frame, maxFrameBytes: limitsPolicy.maxFrameBytes);
    try {
      process.stdin.add(bytes);
    } on Object catch (e) {
      // The worker is gone; its exit restarts it and re-queues this call.
      _log('[${spec.label}] write to worker failed: $e');
    }
  }

  void _sendCancel(WorkerCall c) {
    final String? id = c.requestId;
    if (id == null) return;
    try {
      _send(ProtocolFrame(type: FrameType.cancel, id: id, generation: _generation));
    } on Object {
      // Best effort; the deadline still escalates.
    }
  }

  void _onDeadline(WorkerCall c) {
    if (c.requestId == null || !_inFlight.containsKey(c.requestId)) return;
    if (c.control) {
      _inFlight.remove(c.requestId);
      c.answer(SourceFailed<Map<String, Object?>>(TimeoutFailure('${c.op} exceeded its deadline')));
      return;
    }
    c.timedOut = true;
    for (final CancellationSource r in c.reverseCancels) {
      r.cancel('operation deadline exceeded');
    }
    _sendCancel(c);
    c.graceTimer = Timer(_limits!.cancelGrace, () {
      if (_inFlight.containsKey(c.requestId)) {
        _scheduleRestart('${c.op} for ${c.packageId} did not settle after cooperative cancel', timedOut: c);
      }
    });
  }

  // ---------------------------------------------------------------------------
  // Process lifecycle
  // ---------------------------------------------------------------------------

  Future<SourceOutcome<HandshakeResponse>> _spawn() async {
    final WorkerProcess process;
    try {
      final Future<WorkerProcess> launching = _launching = _launcher(spec);
      process = await launching;
    } on Object catch (e) {
      return SourceFailed<HandshakeResponse>(RuntimeUnavailableFailure('Could not start ${spec.label} worker: $e'));
    } finally {
      _launching = null;
    }
    _live.add(process);
    unawaited(process.exitCode.then((int code) => _onExit(process, code)));
    if (_closing) {
      // The launch completed after cancellation: never leak it.
      await _kill(process);
      return const SourceFailed<HandshakeResponse>(RuntimeUnavailableFailure('Runtime closed during startup'));
    }
    _attach(process);
    final SourceOutcome<HandshakeResponse> outcome = await _sendControl(
      HandshakeRequest(
        protocolVersions: const <int>[protocolVersion],
        maxFrameBytes: limitsPolicy.maxFrameBytes,
      ),
      deadline: switch (limitsPolicy) {
        final SupervisorLimits l => l.operationDeadline,
        final AdoptWorkerLimits a => a.handshakeDeadline,
      },
    );
    if (outcome case SourceSuccess<HandshakeResponse>(:final HandshakeResponse value)) {
      if (value.protocolVersion != protocolVersion) {
        return SourceFailed<HandshakeResponse>(
          ProtocolViolationFailure('Worker negotiated protocol version ${value.protocolVersion}'),
        );
      }
      if (limitsPolicy case final AdoptWorkerLimits adopt) {
        final List<String> missing = adopt.missing(value.limits);
        if (missing.isNotEmpty) {
          return SourceFailed<HandshakeResponse>(
            RuntimeUnavailableFailure(
              '${spec.label} worker reported no ${missing.join(', ')} and the caller supplied none (KTD25)',
            ),
          );
        }
        _limits = adopt.resolve(value.limits);
      }
      _handshake = value;
      _events.add(WorkerStartedEvent(_generation, process.pid));
    }
    return outcome;
  }

  void _attach(WorkerProcess process) {
    _process = process;
    _frames = process.stdout
        .transform(FrameDecoder(maxFrameBytes: limitsPolicy.maxFrameBytes))
        .listen(
          (ProtocolFrame frame) => _onFrame(process, frame),
          onError: (Object error) {
            if (!identical(_process, process)) return;
            final message = error is ProtocolException ? error.toString() : 'stdout error: $error';
            unawaited(_fail(ProtocolViolationFailure(message)));
          },
        );
    final sink = RedactingLineSink(redactor, (String line) => _onLog('[${spec.label}] $line'));
    _drains.add(sink.addStream(process.stderr).catchError((Object _) {}));
    // Writes to a worker that has died fail on `done`; the exit drives the
    // restart, so only record it.
    unawaited(
      process.stdin.done.then<void>(
        (_) {},
        onError: (Object e) {
          if (identical(_process, process)) _log('[${spec.label}] worker stdin closed: $e');
        },
      ),
    );
  }

  /// Logs a supervisor-written line. Everything reaching the log sink passes
  /// through the redactor (KTD9), including text echoed from the worker.
  void _log(String line) => _onLog(redactor.redact(line));

  /// [failure] with its worker-derived message redacted.
  SourceFailure _redacted(SourceFailure failure) => failure.withMessage(redactor.redact(failure.message));

  void _onFrame(WorkerProcess process, ProtocolFrame frame) {
    if (!identical(_process, process)) return;
    if (frame.generation != _generation) {
      unawaited(
        _fail(ProtocolViolationFailure('Frame for generation ${frame.generation}, expected $_generation')),
      );
      return;
    }
    switch (frame.type) {
      case FrameType.response:
        final WorkerCall? c = _inFlight.remove(frame.id);
        if (c == null) {
          unawaited(_fail(ProtocolViolationFailure('Reply for unknown request ${frame.id}')));
          return;
        }
        _settle(c, frame);
      case FrameType.reverseRequest:
        final WorkerCall? origin = _inFlight[frame.originId];
        if (origin == null || frame.op == null || !frame.op!.startsWith('host.')) {
          unawaited(
            _fail(ProtocolViolationFailure('Orphaned reverse request ${frame.id} (originating ${frame.originId})')),
          );
          return;
        }
        unawaited(_handleReverse(frame, origin));
      case FrameType.request || FrameType.cancel || FrameType.reverseResponse || FrameType.event:
        unawaited(_fail(ProtocolViolationFailure('Unexpected ${frame.type.wire} frame from worker')));
    }
  }

  void _settle(WorkerCall c, ProtocolFrame frame) {
    c.stopTimers();
    if (!c.control) _queue.markIdle(c.packageId);
    final Map<String, Object?>? error = frame.error;
    final SourceOutcome<Map<String, Object?>> outcome = error == null
        ? SourceSuccess<Map<String, Object?>>(frame.ok ?? const <String, Object?>{})
        : SourceFailed<Map<String, Object?>>(_redacted(SourceFailure.fromJson(error)));
    if (c.timedOut) {
      c.answer(SourceFailed<Map<String, Object?>>(TimeoutFailure('${c.op} exceeded its deadline')));
    } else {
      c.answer(outcome);
    }
    _pump();
  }

  Future<void> _handleReverse(ProtocolFrame frame, WorkerCall origin) async {
    final int generation = _generation;
    final WorkerProcess? process = _process;
    final ReverseRequestHandler? handler = onReverseRequest;
    final cancel = CancellationSource();
    origin.reverseCancels.add(cancel);
    final request = ReverseRequest(
      op: frame.op!,
      payload: frame.payload ?? const <String, Object?>{},
      packageId: origin.packageId,
      generation: generation,
      cancel: cancel.token,
      interactionTimeout: _limits?.interactionTimeout,
    );
    if (request.isInteraction) _beginInteraction(origin, frame.originId!, generation);
    SourceOutcome<Map<String, Object?>> outcome;
    try {
      outcome = handler == null
          ? SourceFailed<Map<String, Object?>>(CapabilityUnavailableFailure(request.op, 'No browser port configured'))
          : await handler(request);
    } on Object catch (e) {
      outcome = SourceFailed<Map<String, Object?>>(SourceErrorFailure('Reverse request failed: $e'));
    }
    origin.reverseCancels.remove(cancel);
    // A handler of a fenced generation settles after a restart reset the
    // call for its re-send: its bookkeeping belongs to the old generation
    // and must not touch the re-sent call's interaction count or timers.
    if (request.isInteraction && generation == _generation) {
      _endInteraction(origin, frame.originId!, generation);
    }
    // A late reply after a generation change is discarded, never delivered
    // to a newer request.
    if (generation != _generation || !identical(process, _process) || _state != WorkerState.ready) return;
    try {
      _send(
        ProtocolFrame(
          type: FrameType.reverseResponse,
          id: frame.id,
          generation: generation,
          ok: outcome.valueOrNull,
          error: outcome.failureOrNull?.toWire(),
        ),
      );
    } on ProtocolException catch (e) {
      _send(
        ProtocolFrame(
          type: FrameType.reverseResponse,
          id: frame.id,
          generation: generation,
          error: ProtocolViolationFailure(e.message).toWire(),
        ),
      );
    }
  }

  void _beginInteraction(WorkerCall origin, String originId, int generation) {
    final SupervisorLimits limits = _limits!;
    origin
      ..interactions += 1
      ..pauseDeadline();
    // The show's own bound ends the interaction as interaction-required
    // (showBrowserInteraction). This backstop only escalates a show that
    // overruns that bound by a whole cancel grace, like a deadline.
    origin.interactionTimer ??= Timer(limits.interactionTimeout + limits.cancelGrace, () => _onDeadline(origin));
    if (origin.interactions == 1) {
      origin.interactionClock
        ..reset()
        ..start();
      sendEvent(
        WorkerInteractionStarted.op,
        WorkerInteractionStarted(of: originId, timeout: limits.interactionTimeout).toJson(),
        generation: generation,
      );
    }
  }

  void _endInteraction(WorkerCall origin, String originId, int generation) {
    origin.interactions -= 1;
    if (origin.interactions != 0) return;
    origin.interactionTimer?.cancel();
    origin.interactionTimer = null;
    origin.interactionClock.stop();
    origin.resumeDeadline();
    // Written before this show's rres, so the worker resumes its engine
    // deadline before it sees the reply. Dropped for a fenced generation.
    sendEvent(
      WorkerInteractionEnded.op,
      WorkerInteractionEnded(of: originId, paused: origin.interactionClock.elapsed).toJson(),
      generation: generation,
    );
  }

  void _onExit(WorkerProcess process, int code) {
    _live.remove(process);
    if (!identical(process, _process) || _closing) return;
    switch (_state) {
      case WorkerState.ready:
        _scheduleRestart('${spec.label} worker exited unexpectedly with code $code');
      case WorkerState.starting || WorkerState.restarting:
        _detach();
        _failInFlight(RuntimeUnavailableFailure('${spec.label} worker exited with code $code during startup'));
      case WorkerState.idle || WorkerState.failed || WorkerState.closed:
        break;
    }
  }

  void _detach() {
    unawaited(_frames?.cancel());
    _frames = null;
    _process = null;
  }

  void _failInFlight(SourceFailure failure) {
    final List<WorkerCall> calls = _inFlight.values.toList();
    _inFlight.clear();
    _queue.clearBusy();
    for (final c in calls) {
      c
        ..stopTimers()
        ..answer(SourceFailed<Map<String, Object?>>(failure));
    }
  }

  Future<void> _kill(WorkerProcess process) async {
    process.kill();
    await process.exitCode;
  }

  Future<void> _killAllLive() => Future.wait(<Future<void>>[for (final WorkerProcess p in _live.toList()) _kill(p)]);

  void _scheduleRestart(String reason, {WorkerCall? timedOut}) {
    final Future<void> restart = _restart(reason, timedOut: timedOut);
    _restartFuture = restart;
    unawaited(restart);
  }

  Future<void> _restart(String reason, {WorkerCall? timedOut}) async {
    if (_closing || _state != WorkerState.ready) {
      if (timedOut != null && _state == WorkerState.restarting) {
        timedOut.answer(SourceFailed<Map<String, Object?>>(TimeoutFailure('${timedOut.op} exceeded its deadline')));
      }
      return;
    }
    _state = WorkerState.restarting;
    final WorkerProcess? old = _process;
    _detach();
    final List<WorkerCall> interrupted = _inFlight.values.toList();
    _inFlight.clear();
    _queue.clearBusy();
    _generation++;
    if (old != null) await _kill(old);
    if (!_closing) await _fence(_generation);
    if (_closing) {
      // close() began while the old worker was stopping: answer everything
      // that was in flight and never start a new worker.
      for (final c in interrupted) {
        c
          ..stopTimers()
          ..answer(
            identical(c, timedOut)
                ? SourceFailed<Map<String, Object?>>(TimeoutFailure('${c.op} exceeded its deadline'))
                : const SourceFailed<Map<String, Object?>>(CancelledFailure('Runtime closed')),
          );
      }
      return;
    }

    final requeued = <String>[];
    final failed = <String>[];
    for (final WorkerCall c in interrupted.reversed) {
      c.stopTimers();
      if (identical(c, timedOut)) {
        c.answer(SourceFailed<Map<String, Object?>>(TimeoutFailure('${c.op} exceeded its deadline; worker restarted')));
      } else if (c.abandoned || c.isAnswered) {
        continue;
      } else if (c.control) {
        c.answer(const SourceFailed<Map<String, Object?>>(WorkerRestartedFailure('Worker restarted')));
      } else if (c.requeues == 0) {
        c
          ..requeues = 1
          ..resetForRequeue();
        _queue.requeueFront(c.packageId!, c);
        requeued.add(c.packageId!);
        _events.add(OperationRequeuedEvent(_generation, c.packageId!, c.op));
      } else {
        c.answer(
          SourceFailed<Map<String, Object?>>(
            WorkerRestartedFailure('${c.op} for ${c.packageId} was interrupted by a second worker restart'),
          ),
        );
        failed.add(c.packageId!);
      }
    }

    final SourceOutcome<HandshakeResponse> started = await _spawn();
    if (_closing) return;
    if (started is SourceFailed<HandshakeResponse>) {
      await _fail(started.failure);
      return;
    }
    final reloadFailures = <String>[];
    for (final WorkerPackage package in _packages.values.toList()) {
      final SourceOutcome<PackageLoadResponse> loaded = await _reload(package);
      if (loaded is SourceFailed<PackageLoadResponse>) {
        reloadFailures.add(package.packageId);
        _packages.remove(package.packageId);
        _queue.drainPackage(package.packageId, SourceFailed<Map<String, Object?>>(loaded.failure));
      }
      if (_closing || _state != WorkerState.restarting) return;
    }
    _events.add(
      WorkerRestartedEvent(
        _generation,
        reason: reason,
        requeued: requeued,
        failed: failed,
        reloadFailures: reloadFailures,
      ),
    );
    _log('[${spec.label}] worker restarted (generation $_generation): $reason');
    _state = WorkerState.ready;
    _pump();
  }

  /// Reloads [package] from its verified artifact with its current settings.
  Future<SourceOutcome<PackageLoadResponse>> _reload(WorkerPackage package) async {
    final PackageLoadRequest request;
    try {
      request = await _loadRequest(package);
    } on ArtifactIntegrityException catch (e) {
      // The staged bytes no longer match the digest trust admitted.
      return SourceFailed<PackageLoadResponse>(TrustFailure(TrustFailureReason.changed, e.message));
    }
    return _sendControl(request, packageId: package.packageId);
  }

  /// Fences every generation below [validFrom] once, notifying
  /// [onGenerationFenced]. A failing callback is logged, never fatal.
  Future<void> _fence(int validFrom) async {
    if (validFrom <= _fencedThrough) return;
    _fencedThrough = validFrom;
    try {
      await onGenerationFenced?.call(validFrom);
    } on Object catch (e) {
      _log('[${spec.label}] fencing generations below $validFrom failed: $e');
    }
  }

  Future<void> _fail(SourceFailure unredacted) async {
    if (_state == WorkerState.failed || _state == WorkerState.closed) return;
    final SourceFailure failure = _redacted(unredacted);
    _state = WorkerState.failed;
    _failure = failure;
    _events.add(WorkerFailedEvent(_generation, failure));
    if (!_closing) _log('[${spec.label}] worker session failed: $failure');
    final WorkerProcess? process = _process;
    _detach();
    _failInFlight(failure);
    _queue.drainAll(SourceFailed<Map<String, Object?>>(failure));
    _packages.clear();
    if (process != null) await _kill(process);
    await _fence(_generation + 1);
  }

  /// Shuts the worker down: graceful `shutdown` bounded by
  /// [SupervisorLimits.shutdownGrace], then kill. Pending calls fail with
  /// [CancelledFailure]. Completes only after every process this supervisor
  /// started has exited and its stderr is drained. Idempotent.
  Future<void> close() => _closeFuture ??= _closeInternal();

  Future<void> _closeInternal() async {
    _closing = true;
    const closedFailure = CancelledFailure('Runtime closed');
    _queue.drainAll(const SourceFailed<Map<String, Object?>>(closedFailure));
    final WorkerProcess? process = _process;
    if (process != null && _state == WorkerState.ready) {
      const request = ShutdownRequest();
      final c = WorkerCall(
        packageId: null,
        op: request.operation.wire,
        payload: request.toJson(),
        deadline: _limits!.shutdownGrace,
        cancel: CancellationToken.none,
        control: true,
      );
      _dispatch(c);
      await Future.any(<Future<void>>[c.completer.future, process.exitCode]);
      await process.exitCode.timeout(_limits!.shutdownGrace, onTimeout: () => -1);
    }
    _detach();
    _failInFlight(closedFailure);
    final Future<WorkerProcess>? launching = _launching;
    if (launching != null) {
      try {
        await launching;
      } on Object {
        // A failed launch has nothing to clean up.
      }
      // _spawn kills a process whose launch completed after close began.
      await Future<void>.delayed(Duration.zero);
    }
    await _killAllLive();
    // A restart in progress notices _closing, answers its calls, and starts
    // nothing; wait for it, then for anything it launched meanwhile.
    final Future<void>? restart = _restartFuture;
    if (restart != null) await restart;
    await _killAllLive();
    await Future.wait(_drains);
    // Every generation is over: late reverse replies are discarded and the
    // owner closes their browser sessions.
    await _fence(_generation + 1);
    _state = WorkerState.closed;
  }
}
