import 'dart:isolate';

import 'package:quickjs/quickjs.dart';

/// QuickJS resource limits for one Paperback source runtime.
final class PaperbackRuntimeLimits {
  PaperbackRuntimeLimits({
    required this.memoryLimitBytes,
    required this.maxStackBytes,
    required this.operationDeadline,
    required this.jobSlice,
  }) {
    if (memoryLimitBytes <= 0) throw ArgumentError.value(memoryLimitBytes, 'memoryLimitBytes', 'must be positive');
    if (maxStackBytes <= 0) throw ArgumentError.value(maxStackBytes, 'maxStackBytes', 'must be positive');
    if (operationDeadline <= Duration.zero) {
      throw ArgumentError.value(operationDeadline, 'operationDeadline', 'must be positive');
    }
    if (jobSlice <= Duration.zero) throw ArgumentError.value(jobSlice, 'jobSlice', 'must be positive');
  }

  /// Conservative defaults safe for both desktop and mobile worker isolates.
  factory PaperbackRuntimeLimits.defaults({
    int memoryLimitBytes = 64 * 1024 * 1024,
    int maxStackBytes = 256 * 1024,
    Duration operationDeadline = const Duration(seconds: 60),
    Duration jobSlice = const Duration(milliseconds: 5),
  }) => PaperbackRuntimeLimits(
    memoryLimitBytes: memoryLimitBytes,
    maxStackBytes: maxStackBytes,
    operationDeadline: operationDeadline,
    jobSlice: jobSlice,
  );

  /// Probes the worker isolate's available native thread stack once and picks
  /// a safe JS stack cap below it.
  static Future<PaperbackRuntimeLimits> forCurrentDevice({
    Duration operationDeadline = const Duration(seconds: 60),
  }) async {
    final int? available = await Isolate.run(QuickJs.threadStackAvailable);
    final int stack = available == null
        ? 256 * 1024
        : (available ~/ 2).clamp(128 * 1024, 1024 * 1024);
    return PaperbackRuntimeLimits.defaults(
      maxStackBytes: stack,
      operationDeadline: operationDeadline,
    );
  }

  /// QuickJS heap limit for the source's runtime.
  final int memoryLimitBytes;

  /// JS stack limit, measured from the outermost engine entry. Must be below
  /// the worker thread's real stack (see `QuickJs.threadStackAvailable`).
  final int maxStackBytes;

  /// Deadline for one operation, measured from its start. Enforced inside JS
  /// by the interrupt handler and around host waits by a Dart timer.
  final Duration operationDeadline;

  /// Longest run of pending jobs before the runtime yields one event-loop
  /// turn, so a microtask loop cannot starve cancellation or I/O.
  final Duration jobSlice;

  Map<String, Object?> toJson() => <String, Object?>{
    'memoryLimitBytes': memoryLimitBytes,
    'maxStackBytes': maxStackBytes,
    'operationDeadlineMicros': operationDeadline.inMicroseconds,
    'jobSliceMicros': jobSlice.inMicroseconds,
  };

  @override
  String toString() =>
      'PaperbackRuntimeLimits(memory: $memoryLimitBytes, stack: $maxStackBytes, '
      'deadline: $operationDeadline, slice: $jobSlice)';
}
