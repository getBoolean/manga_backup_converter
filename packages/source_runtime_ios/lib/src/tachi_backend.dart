import 'dart:io';

import 'package:meta/meta.dart';
import 'package:source_runtime/source_runtime.dart';
import 'package:source_runtime_ios/src/in_vm_worker.dart';
import 'package:source_runtime_ios/src/ios_jvm_runtime.dart';

/// [SourceIdentity.ecosystem] of Tachi sources (same value as the desktop
/// provider, so references are portable).
const String iosTachiEcosystem = 'tachi';

/// Host compatibility of artifacts prepared by the iOS worker. Part of their
/// cache identity together with the worker-reported converter version, which
/// carries the rewrite pass version (KTD5, KTD11): an iOS-prepared JAR is never
/// mistaken for a desktop one and the reverse.
const String iosTachiHostCompatibility = 'tachi-host.1+ios';

/// How the iOS Tachi backend runs (U9).
///
/// Every limit is explicit: there is no iOS sizing rule until the KTD25
/// benchmark runs on physical iPhones, and nothing here is a default.
@immutable
final class IosTachiConfig {
  const IosTachiConfig({
    required this.limits,
    required this.nativeDeadline,
    required this.stateRoot,
    this.replay = const <String>[],
    this.replayHang = const <String>[],
    this.browser = true,
  });

  /// Supervisor limits. [SupervisorLimits.operationDeadline] is the Dart-side
  /// backstop and must exceed [nativeDeadline].
  final SupervisorLimits limits;

  /// Native per-operation deadline armed in the dispatcher's watchdog.
  final Duration nativeDeadline;

  /// Parent of each worker generation's package state directory.
  final Directory stateRoot;

  /// Capture directories for fail-closed replay (tests); empty for live use.
  final List<String> replay;

  /// Replay only: hosts whose requests never get an answer (deadline tests).
  final List<String> replayHang;

  /// Whether the worker may use the browser port.
  final bool browser;
}

/// Local Tachi backend on iOS (U9; KTD11, KTD12, KTD23).
///
/// Mirrors `AndroidTachiBackend`: a thin launcher and scope factory that runs
/// the shared Tachi worker inside the process-lifetime embedded VM
/// ([IosJvmRuntime]) over [InVmWorkerProcess]. The composition root composes
/// `TachiRuntime` (`tachi_plugin_loader`) over [scope] for catalog discovery,
/// preparation and package hosting (KTD16).
final class IosTachiBackend {
  IosTachiBackend({required this.runtime, required this.config}) {
    if (config.nativeDeadline >= config.limits.operationDeadline) {
      throw ArgumentError('nativeDeadline must be shorter than limits.operationDeadline (the Dart backstop)');
    }
  }

  /// Ecosystem name of the provider composed over this backend.
  static const String ecosystem = iosTachiEcosystem;

  /// Worker label in logs and supervisor events.
  static const String label = 'jvm-ios';

  final IosJvmRuntime runtime;
  final IosTachiConfig config;

  /// The spec the supervisor launches.
  WorkerSpec get spec => const WorkerSpec(label: label, executable: 'in-vm:mangabackup.tachi.ios.IosWorkerHost');

  /// Launcher for [WorkerSupervisor] / [ConversionRuntimeScope].
  WorkerLauncher get launcher {
    var generation = 0;
    return inVmWorkerLauncher(runtime, () => _options(++generation));
  }

  /// A conversion-scoped owner of the Tachi worker and optional browser bridge.
  ConversionRuntimeScope scope({
    BrowserPort? browserPort,
    BrowserSourceResolver? resolveBrowserSource,
    void Function(String line)? onLog,
    Redactor? redactor,
    BackgroundGate? gate,
  }) {
    late final ConversionRuntimeScope created;
    return created = ConversionRuntimeScope(
      workerSpec: spec,
      limits: config.limits,
      launcher: launcher,
      browserPort: browserPort,
      resolveBrowserSource:
          resolveBrowserSource ??
          (String? packageId, String sourceId) {
            if (packageId == null) return null;
            final ArtifactBinding? artifact = created.supervisor?.artifactOf(packageId);
            if (artifact == null) return null;
            return SourceIdentity(
              ecosystem: iosTachiEcosystem,
              packageId: packageId,
              sourceId: sourceId,
              artifact: artifact,
            );
          },
      onLog: onLog,
      redactor: redactor,
      gate: gate,
    );
  }

  /// A supervisor of the Tachi worker (for callers that own it directly).
  WorkerSupervisor supervisor({void Function(String line)? onLog, Redactor? redactor}) =>
      WorkerSupervisor(spec: spec, limits: config.limits, launcher: launcher, onLog: onLog, redactor: redactor);

  String _options(int generation) {
    final state = '${config.stateRoot.path}/gen-$generation-${DateTime.now().microsecondsSinceEpoch}';
    final SupervisorLimits l = config.limits;
    return <String>[
      'stateDir=$state',
      'nativeDeadlineMs=${config.nativeDeadline.inMilliseconds}',
      'browser=${config.browser}',
      // The worker reports the limits the supervisor enforces (KTD25); they
      // are explicit overrides, not a sizing rule.
      'limit.poolSize=${l.maxConcurrentPackages}',
      'limit.operationDeadlineMs=${l.operationDeadline.inMilliseconds}',
      'limit.cancelGraceMs=${l.cancelGrace.inMilliseconds}',
      'limit.interactionTimeoutMs=${l.interactionTimeout.inMilliseconds}',
      'limit.shutdownGraceMs=${l.shutdownGrace.inMilliseconds}',
      for (final String r in config.replay) 'replay=$r',
      for (final String h in config.replayHang) 'replayHang=$h',
    ].join('\n');
  }
}
