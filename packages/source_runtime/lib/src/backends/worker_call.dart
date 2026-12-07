/// Internal per-call timer state and fair per-package queue for
/// `WorkerSupervisor`.
library;

import 'dart:async';
import 'dart:collection';

import 'package:source_runtime/src/contracts/cancellation.dart';
import 'package:source_runtime/src/contracts/outcome.dart';

/// Tracks one queued or in-flight supervisor request, its pauseable deadline,
/// cooperative cancel grace, interaction backstop, and child reverse cancels.
class WorkerCall {
  WorkerCall({
    required this.packageId,
    required this.op,
    required this.payload,
    required this.cancel,
    this.deadline,
    this.coalesceKey,
    this.control = false,
  });

  final String? packageId;
  final String op;
  final Map<String, Object?> payload;

  /// `null` means the supervisor's operation deadline, resolved at dispatch.
  final Duration? deadline;
  final CancellationToken cancel;
  final String? coalesceKey;

  /// Handshake, shutdown and restart reloads bypass the package queue.
  final bool control;
  final Completer<SourceOutcome<Map<String, Object?>>> completer = Completer<SourceOutcome<Map<String, Object?>>>();
  final List<CancellationSource> reverseCancels = <CancellationSource>[];

  String? requestId;
  int requeues = 0;

  /// The caller has been answered (cancelled or superseded); the reply is
  /// discarded when it arrives, but the package slot stays held until then.
  bool abandoned = false;
  bool timedOut = false;
  Timer? graceTimer;
  Timer? interactionTimer;
  int interactions = 0;

  /// Time since the current run of overlapping interactions began.
  final Stopwatch interactionClock = Stopwatch();

  Timer? _deadlineTimer;
  Duration _remaining = Duration.zero;
  final Stopwatch _clock = Stopwatch();
  void Function()? _onExpire;

  bool get isAnswered => completer.isCompleted;

  void answer(SourceOutcome<Map<String, Object?>> outcome) {
    if (!completer.isCompleted) completer.complete(outcome);
  }

  void startDeadline(Duration deadline, void Function() onExpire) {
    _onExpire = onExpire;
    _remaining = deadline;
    _resumeDeadline();
  }

  void pauseDeadline() {
    final Timer? timer = _deadlineTimer;
    if (timer == null) return;
    timer.cancel();
    _deadlineTimer = null;
    _remaining -= _clock.elapsed;
    _clock
      ..stop()
      ..reset();
  }

  void resumeDeadline() {
    if (_deadlineTimer != null || _onExpire == null || timedOut) return;
    _resumeDeadline();
  }

  void _resumeDeadline() {
    _clock
      ..reset()
      ..start();
    _deadlineTimer = Timer(_remaining.isNegative ? Duration.zero : _remaining, () {
      _deadlineTimer = null;
      _onExpire?.call();
    });
  }

  void stopTimers() {
    _deadlineTimer?.cancel();
    _deadlineTimer = null;
    graceTimer?.cancel();
    graceTimer = null;
    interactionTimer?.cancel();
    interactionTimer = null;
    for (final CancellationSource c in reverseCancels) {
      c.cancel('operation settled');
    }
    reverseCancels.clear();
  }

  void resetForRequeue() {
    stopTimers();
    requestId = null;
    timedOut = false;
    interactions = 0;
    interactionClock
      ..stop()
      ..reset();
    _onExpire = null;
  }
}

/// Round-robin per-package FIFO queue enforcing at most one in-flight call
/// per package.
class PackageCallQueue {
  final Map<String, Queue<WorkerCall>> _queues = <String, Queue<WorkerCall>>{};
  final List<String> _order = <String>[];
  final Set<String> _busy = <String>{};
  int _roundRobin = 0;

  int get busyCount => _busy.length;

  void markBusy(String packageId) => _busy.add(packageId);

  void markIdle(String? packageId) => _busy.remove(packageId);

  void clearBusy() => _busy.clear();

  void enqueue(String packageId, WorkerCall call) {
    final Queue<WorkerCall> queue = _queues.putIfAbsent(packageId, () {
      _order.add(packageId);
      return Queue<WorkerCall>();
    });
    queue.add(call);
  }

  void requeueFront(String packageId, WorkerCall call) {
    _queues[packageId]!.addFirst(call);
  }

  void remove(WorkerCall call) {
    _queues[call.packageId]?.remove(call);
  }

  void supersedeQueued(String packageId, String coalesceKey, SourceOutcome<Map<String, Object?>> outcome) {
    final Queue<WorkerCall>? queue = _queues[packageId];
    if (queue == null) return;
    queue.removeWhere((WorkerCall c) {
      if (c.coalesceKey != coalesceKey) return false;
      c.answer(outcome);
      return true;
    });
  }

  WorkerCall? nextReady() {
    for (var i = 0; i < _order.length; i++) {
      final String pkg = _order[(_roundRobin + i) % _order.length];
      final Queue<WorkerCall>? queue = _queues[pkg];
      if (queue == null || queue.isEmpty || _busy.contains(pkg)) continue;
      _roundRobin = (_roundRobin + i + 1) % _order.length;
      return queue.removeFirst();
    }
    return null;
  }

  void drainPackage(String packageId, SourceOutcome<Map<String, Object?>> outcome) {
    final Queue<WorkerCall>? queue = _queues[packageId];
    if (queue == null) return;
    while (queue.isNotEmpty) {
      queue.removeFirst().answer(outcome);
    }
  }

  void drainAll(SourceOutcome<Map<String, Object?>> outcome) {
    for (final Queue<WorkerCall> queue in _queues.values) {
      while (queue.isNotEmpty) {
        queue.removeFirst().answer(outcome);
      }
    }
  }
}
