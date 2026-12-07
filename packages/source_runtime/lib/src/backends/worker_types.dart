/// Configuration, state, and event types for `WorkerSupervisor` (KTD4, KTD25).
library;

import 'dart:typed_data';

import 'package:meta/meta.dart';
import 'package:source_runtime/src/backends/artifact_cache.dart';
import 'package:source_runtime/src/backends/protocol.dart';
import 'package:source_runtime/src/contracts/cancellation.dart';
import 'package:source_runtime/src/contracts/identity.dart';
import 'package:source_runtime/src/contracts/outcome.dart';

/// Where a supervisor's runtime limits come from (KTD25).
///
/// - [SupervisorLimits]: the caller supplies every limit; worker-reported
///   limits are recorded in the handshake but not used.
/// - [AdoptWorkerLimits]: the caller opts in to the limits the worker reports
///   in its handshake (derived from its benchmarked sizing rule on this
///   device). Any limit the caller supplies takes precedence. A limit neither
///   side supplies fails the start: nothing is invented.
sealed class SupervisorLimitsPolicy {
  const SupervisorLimitsPolicy();

  /// The KTD4 frame limit; a protocol rule, not a worker-reported value.
  int get maxFrameBytes;
}

/// Runtime limits for a supervised worker (KTD25).
///
/// Every value is required: no default ships without benchmark evidence.
/// Contract tests pass small overrides. [maxFrameBytes] is the KTD4 protocol
/// rule and is overridable only so tests can exercise the limit cheaply.
@immutable
final class SupervisorLimits extends SupervisorLimitsPolicy {
  const SupervisorLimits({
    required this.maxConcurrentPackages,
    required this.operationDeadline,
    required this.cancelGrace,
    required this.interactionTimeout,
    required this.shutdownGrace,
    this.maxFrameBytes = protocolMaxFrameBytes,
  }) : assert(maxConcurrentPackages > 0, 'maxConcurrentPackages must be positive');

  /// Packages that may execute concurrently in the worker's thread pool.
  final int maxConcurrentPackages;

  /// Deadline per operation, measured from dispatch (queue wait excluded).
  final Duration operationDeadline;

  /// Time allowed after a cooperative cancel before the worker is restarted.
  final Duration cancelGrace;

  /// Bound on a visible user browser interaction; that time is excluded from
  /// [operationDeadline]. The show itself answers `interaction-required` at
  /// this bound; the supervisor escalates only a show still pending a
  /// [cancelGrace] later. The worker is told when the exclusion starts and
  /// ends (`interaction.started`, `interaction.ended`).
  final Duration interactionTimeout;

  /// Bound on graceful shutdown before the process is killed.
  final Duration shutdownGrace;

  @override
  final int maxFrameBytes;
}

/// Adopts the limits a worker reports in its handshake (`limits`, KTD25),
/// with every caller-supplied limit taking precedence.
///
/// [handshakeDeadline] bounds the handshake itself, before the worker has
/// reported anything; the caller must choose it. After each handshake
/// (including restarts) the supervisor resolves its [SupervisorLimits] from
/// the caller's values and the worker's `poolSize`, `operationDeadlineMs`,
/// `cancelGraceMs`, `interactionTimeoutMs` and `shutdownGraceMs`. A limit
/// missing from both fails the start with [RuntimeUnavailableFailure].
@immutable
final class AdoptWorkerLimits extends SupervisorLimitsPolicy {
  const AdoptWorkerLimits({
    required this.handshakeDeadline,
    this.maxConcurrentPackages,
    this.operationDeadline,
    this.cancelGrace,
    this.interactionTimeout,
    this.shutdownGrace,
    this.maxFrameBytes = protocolMaxFrameBytes,
  });

  /// Deadline for the handshake reply.
  final Duration handshakeDeadline;
  final int? maxConcurrentPackages;
  final Duration? operationDeadline;
  final Duration? cancelGrace;
  final Duration? interactionTimeout;
  final Duration? shutdownGrace;

  @override
  final int maxFrameBytes;

  /// Names of the limits neither the caller nor [reported] supplies, using
  /// the handshake's wire names.
  List<String> missing(WorkerReportedLimits? reported) => <String>[
    if ((maxConcurrentPackages ?? reported?.poolSize) == null) 'poolSize',
    if ((operationDeadline ?? reported?.operationDeadline) == null) 'operationDeadlineMs',
    if ((cancelGrace ?? reported?.cancelGrace) == null) 'cancelGraceMs',
    if ((interactionTimeout ?? reported?.interactionTimeout) == null) 'interactionTimeoutMs',
    if ((shutdownGrace ?? reported?.shutdownGrace) == null) 'shutdownGraceMs',
  ];

  /// The effective limits: each caller value, else the worker's. Throws
  /// [ArgumentError] when [missing] is not empty.
  SupervisorLimits resolve(WorkerReportedLimits? reported) {
    final List<String> absent = missing(reported);
    if (absent.isNotEmpty) throw ArgumentError('No value for ${absent.join(', ')}');
    return SupervisorLimits(
      maxConcurrentPackages: maxConcurrentPackages ?? reported!.poolSize!,
      operationDeadline: operationDeadline ?? reported!.operationDeadline!,
      cancelGrace: cancelGrace ?? reported!.cancelGrace!,
      interactionTimeout: interactionTimeout ?? reported!.interactionTimeout!,
      shutdownGrace: shutdownGrace ?? reported!.shutdownGrace!,
      maxFrameBytes: maxFrameBytes,
    );
  }
}

/// A package hosted by the worker, retained so a restart can reload it from
/// its verified artifact with its current settings.
final class WorkerPackage {
  WorkerPackage({required this.packageId, required this.artifact, required this.settings});

  final String packageId;

  /// Lease on the verified, privately staged artifact.
  final ArtifactLease artifact;

  /// Settings snapshot; secrets are sent to the worker but never logged.
  final SettingsSnapshot settings;

  /// The same package with [settings] replaced.
  WorkerPackage withSettings(SettingsSnapshot settings) =>
      WorkerPackage(packageId: packageId, artifact: artifact, settings: settings);
}

/// A worker-initiated `host.browser.*` request (KTD4 reverse request).
final class ReverseRequest {
  const ReverseRequest({
    required this.op,
    required this.payload,
    required this.packageId,
    required this.generation,
    required this.cancel,
    this.interactionTimeout,
  });

  final String op;
  final Uint8List payload;

  /// Package whose operation issued the request.
  final String? packageId;
  final int generation;

  /// Cancelled when the originating operation's deadline expires or the
  /// worker generation changes.
  final CancellationToken cancel;

  /// The supervisor's bound on a visible interaction, from its effective
  /// limits; a handler passes it to `showBrowserInteraction` for
  /// `host.browser.show`.
  final Duration? interactionTimeout;

  /// Whether the request is a visible interaction, whose time is excluded
  /// from the operation deadline.
  bool get isInteraction => op == 'host.browser.show';
}

/// Handles reverse requests, typically by forwarding to a `BrowserPort`.
typedef ReverseRequestHandler = Future<SourceOutcome<Uint8List>> Function(ReverseRequest request);

/// Supervisor lifecycle states.
enum WorkerState { idle, starting, ready, restarting, failed, closed }

/// Something the conversion report must record.
sealed class SupervisorEvent {
  const SupervisorEvent(this.generation);

  final int generation;
}

/// A worker process completed its handshake.
final class WorkerStartedEvent extends SupervisorEvent {
  const WorkerStartedEvent(super.generation, this.pid);

  final int pid;
}

/// An in-flight operation of another package was re-queued after a restart
/// and reported as `worker-restarted` (KTD4: once only).
final class OperationRequeuedEvent extends SupervisorEvent {
  const OperationRequeuedEvent(super.generation, this.packageId, this.op);

  final String packageId;
  final String op;
}

/// The worker was restarted.
final class WorkerRestartedEvent extends SupervisorEvent {
  const WorkerRestartedEvent(
    super.generation, {
    required this.reason,
    required this.requeued,
    required this.failed,
    required this.reloadFailures,
  });

  final String reason;

  /// Packages whose interrupted operations were re-queued.
  final List<String> requeued;

  /// Packages whose operations failed because they were interrupted twice.
  final List<String> failed;

  /// Packages that could not be reloaded from their verified artifacts.
  final List<String> reloadFailures;
}

/// The session failed visibly (protocol violation or failed restart).
final class WorkerFailedEvent extends SupervisorEvent {
  const WorkerFailedEvent(super.generation, this.failure);

  final SourceFailure failure;
}
