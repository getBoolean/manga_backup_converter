/// Conversion-scoped owner of a [WorkerSupervisor] and its
/// [BrowserReverseBridge] (KTD4 ownership).
library;

import 'dart:async';

import 'package:source_runtime/src/backends/browser_reverse_bridge.dart';
import 'package:source_runtime/src/backends/protocol.dart';
import 'package:source_runtime/src/backends/redaction.dart';
import 'package:source_runtime/src/backends/worker_process.dart';
import 'package:source_runtime/src/backends/worker_supervisor.dart';
import 'package:source_runtime/src/backends/worker_types.dart';
import 'package:source_runtime/src/contracts/background_gate.dart';
import 'package:source_runtime/src/contracts/browser_port.dart';
import 'package:source_runtime/src/contracts/outcome.dart';

/// Conversion-scoped owner of the Tachi JVM worker (KTD4 ownership): created
/// before loading, starts the worker on first use, and is closed in a `finally`
/// covering loading through publication.
///
/// With a [browserPort], creates a [BrowserReverseBridge] serving the worker's
/// `host.browser.*` reverse requests and fences/closes it with the worker.
class ConversionRuntimeScope {
  ConversionRuntimeScope({
    required this.limits,
    this.workerSpec,
    this.launcher,
    this.browserPort,
    this.resolveBrowserSource,
    this.onLog,
    Redactor? redactor,
    this.onGenerationFenced,
    this.gate,
  }) : redactor = redactor ?? Redactor();

  /// Worker spec; `null` makes [worker] return [CapabilityUnavailableFailure].
  final WorkerSpec? workerSpec;

  /// Limits for the worker: fixed, or adopted from its handshake.
  final SupervisorLimitsPolicy limits;
  final WorkerLauncher? launcher;

  /// Browser access for the worker; `null` answers every `host.browser.*`
  /// request with [CapabilityUnavailableFailure].
  final BrowserPort? browserPort;

  /// Resolves the identity a worker package may open a browser session for;
  /// `null` (or a `null` result) refuses the request.
  final BrowserSourceResolver? resolveBrowserSource;
  final void Function(String line)? onLog;
  final Redactor redactor;
  final FutureOr<void> Function(int generation)? onGenerationFenced;

  /// The app-lifecycle gate every worker call passes through.
  final BackgroundGate? gate;

  WorkerSupervisor? _supervisor;
  BrowserReverseBridge? _bridge;
  Future<void>? _closeFuture;

  /// Browser bridge created so far, if any.
  BrowserReverseBridge? get bridge => _bridge;

  /// Supervisor created so far, if any.
  WorkerSupervisor? get supervisor => _supervisor;

  /// Runs [body] with a new scope and always awaits [close] afterwards, so a
  /// failure is returned only after the worker has exited.
  static Future<T> run<T>(ConversionRuntimeScope scope, Future<T> Function(ConversionRuntimeScope scope) body) async {
    try {
      return await body(scope);
    } finally {
      await scope.close();
    }
  }

  /// Returns the started supervisor, creating it on first use.
  Future<SourceOutcome<WorkerSupervisor>> worker() async {
    if (_closeFuture != null) {
      return const SourceFailed<WorkerSupervisor>(RuntimeUnavailableFailure('Conversion runtime scope closed'));
    }
    final WorkerSpec? spec = workerSpec;
    if (spec == null) {
      return const SourceFailed<WorkerSupervisor>(
        CapabilityUnavailableFailure('worker.jvm', 'No jvm worker is configured on this host'),
      );
    }
    if (_supervisor == null) {
      final SourceFailed<WorkerSupervisor>? refused = gate?.refusal<WorkerSupervisor>();
      if (refused != null) return refused;
      _supervisor = _create(spec);
    }
    final SourceOutcome<HandshakeResponse> started = await _supervisor!.start();
    return started.map((_) => _supervisor!);
  }

  WorkerSupervisor _create(WorkerSpec spec) {
    final BrowserPort? port = browserPort;
    final BrowserReverseBridge? bridge = port == null
        ? null
        : _bridge = BrowserReverseBridge(
            port: port,
            interactionTimeout: switch (limits) {
              final SupervisorLimits l => l.interactionTimeout,
              AdoptWorkerLimits(:final Duration? interactionTimeout) => interactionTimeout,
            },
            resolveSource: (String? packageId, String sourceId) => resolveBrowserSource?.call(packageId, sourceId),
            onLog: (String line) => onLog?.call(redactor.redact('[${spec.label}] $line')),
          );
    final supervisor = WorkerSupervisor(
      spec: spec,
      limits: limits,
      launcher: launcher,
      onReverseRequest: bridge?.handle,
      onLog: onLog,
      redactor: redactor,
      onGenerationFenced: (int generation) async {
        await bridge?.fence(generation);
        await onGenerationFenced?.call(generation);
      },
      gate: gate,
    );
    bridge?.emitEvent = supervisor.sendEvent;
    return supervisor;
  }

  /// Closes the worker, then its browser bridge, and waits for both. Idempotent.
  Future<void> close() => _closeFuture ??= () async {
    await _supervisor?.close();
    await _bridge?.close();
  }();
}
