import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show immutable, kIsWeb;
import 'package:manga_backup_core/manga_backup_core.dart';
import 'package:mangabackupconverter/src/features/conversion/application/conversion_service.dart';
import 'package:mangabackupconverter/src/features/conversion/application/web_conversion_client.dart';
import 'package:mangabackupconverter/src/features/conversion/data/conversion_file_io.dart';
import 'package:path/path.dart' as p;
import 'package:riverpod/riverpod.dart';

/// Lifecycle status of the active conversion run.
enum ConversionRunStatus { idle, running, completed, failed }

/// Summary counts from a completed conversion report.
@immutable
final class ConversionReportSummary {
  const ConversionReportSummary({
    required this.transferred,
    required this.excluded,
    required this.unrepresentable,
    required this.unresolved,
    this.partialAccepted = false,
  });

  factory ConversionReportSummary.fromReport(
    ConversionReport report, {
    bool partialAccepted = false,
  }) {
    var transferred = 0;
    var excluded = 0;
    var unrepresentable = 0;
    var unresolved = 0;
    for (final ReportEntry entry in report.entries) {
      switch (entry.disposition) {
        case RecordDisposition.transferred:
          transferred++;
        case RecordDisposition.excluded:
          excluded++;
        case RecordDisposition.unrepresentable:
          unrepresentable++;
        case RecordDisposition.unresolved:
          unresolved++;
      }
    }
    return ConversionReportSummary(
      transferred: transferred,
      excluded: excluded,
      unrepresentable: unrepresentable,
      unresolved: unresolved,
      partialAccepted: partialAccepted,
    );
  }

  factory ConversionReportSummary.fromJson(
    Map<String, Object?>? json, {
    bool partialAccepted = false,
  }) {
    if (json == null) {
      return ConversionReportSummary(
        transferred: 0,
        excluded: 0,
        unrepresentable: 0,
        unresolved: 0,
        partialAccepted: partialAccepted,
      );
    }
    final Object? rawEntries = json['entries'];
    var transferred = 0;
    var excluded = 0;
    var unrepresentable = 0;
    var unresolved = 0;
    if (rawEntries is List<Object?>) {
      for (final Object? item in rawEntries) {
        if (item is Map<String, Object?>) {
          switch (item['disposition']) {
            case 'transferred':
              transferred++;
            case 'excluded':
              excluded++;
            case 'unrepresentable':
              unrepresentable++;
            case 'unresolved':
              unresolved++;
          }
        }
      }
    }
    return ConversionReportSummary(
      transferred: transferred,
      excluded: excluded,
      unrepresentable: unrepresentable,
      unresolved: unresolved,
      partialAccepted: partialAccepted,
    );
  }

  final int transferred;
  final int excluded;
  final int unrepresentable;
  final int unresolved;
  final bool partialAccepted;
}

/// Immutable state shared across the 4 routed conversion step pages.
@immutable
final class ConversionFlowState {
  const ConversionFlowState({
    this.inputBytes,
    this.inputName,
    this.sourceFormat,
    this.targetFormat,
    this.repoUrls = const <String>[],
    this.extensionsText = '',
    this.sourcesText = '',
    this.acceptPartial = false,
    this.status = ConversionRunStatus.idle,
    this.progressCurrent = 0,
    this.progressTotal = 0,
    this.progressMessage = '',
    this.outputBytes,
    this.outputName,
    this.savedLocation,
    this.report,
    this.errorMessage,
  });

  final Uint8List? inputBytes;
  final String? inputName;
  final BackupFormat? sourceFormat;
  final BackupFormat? targetFormat;
  final List<String> repoUrls;
  final String extensionsText;
  final String sourcesText;
  final bool acceptPartial;
  final ConversionRunStatus status;
  final int progressCurrent;
  final int progressTotal;
  final String progressMessage;
  final Uint8List? outputBytes;
  final String? outputName;
  final String? savedLocation;
  final ConversionReportSummary? report;
  final String? errorMessage;

  bool get hasBackup =>
      inputBytes != null && inputName != null && sourceFormat != null;

  bool get hasTarget => targetFormat != null;

  /// Direct 1:1 conversions (e.g. Tachi ↔ Tachimanga) skip Step 3 (Sources).
  bool get needsSourcesStep {
    if (sourceFormat == null || targetFormat == null) return true;
    return determineStrategy(sourceFormat!, targetFormat!) is! DirectConversion;
  }

  Set<String> get parsedExtensionIds => _parseCsv(extensionsText);
  Set<String> get parsedSourceIds => _parseCsv(sourcesText);

  bool get canRunConversion {
    if (!hasBackup || !hasTarget) return false;
    if (!needsSourcesStep) return true;
    return repoUrls.isNotEmpty;
  }

  static Set<String> _parseCsv(String raw) => <String>{
    for (final String part in raw.split(RegExp(r'[\n,]')))
      if (part.trim().isNotEmpty) part.trim(),
  };

  ConversionFlowState copyWith({
    Uint8List? inputBytes,
    String? inputName,
    BackupFormat? sourceFormat,
    BackupFormat? targetFormat,
    bool clearTarget = false,
    List<String>? repoUrls,
    String? extensionsText,
    String? sourcesText,
    bool? acceptPartial,
    ConversionRunStatus? status,
    int? progressCurrent,
    int? progressTotal,
    String? progressMessage,
    Uint8List? outputBytes,
    String? outputName,
    String? savedLocation,
    ConversionReportSummary? report,
    String? errorMessage,
    bool clearRunResult = false,
  }) => ConversionFlowState(
    inputBytes: inputBytes ?? this.inputBytes,
    inputName: inputName ?? this.inputName,
    sourceFormat: sourceFormat ?? this.sourceFormat,
    targetFormat: clearTarget ? null : (targetFormat ?? this.targetFormat),
    repoUrls: repoUrls ?? this.repoUrls,
    extensionsText: extensionsText ?? this.extensionsText,
    sourcesText: sourcesText ?? this.sourcesText,
    acceptPartial: acceptPartial ?? this.acceptPartial,
    status: status ?? this.status,
    progressCurrent: progressCurrent ?? this.progressCurrent,
    progressTotal: progressTotal ?? this.progressTotal,
    progressMessage: progressMessage ?? this.progressMessage,
    outputBytes: clearRunResult ? null : (outputBytes ?? this.outputBytes),
    outputName: clearRunResult ? null : (outputName ?? this.outputName),
    savedLocation: clearRunResult
        ? null
        : (savedLocation ?? this.savedLocation),
    report: clearRunResult ? null : (report ?? this.report),
    errorMessage: clearRunResult ? null : (errorMessage ?? this.errorMessage),
  );
}

/// Detects the most likely [BackupFormat] from a backup filename.
BackupFormat? detectBackupFormat(String fileName) {
  final String lower = fileName.toLowerCase();
  for (final BackupFormat f in BackupFormat.values) {
    for (final String ext in f.extensions) {
      if (lower.endsWith(ext)) return f;
    }
  }
  return null;
}

/// Controller driving the 4-step conversion wizard across Desktop, Mobile,
/// and Web.
final class ConversionFlowController extends Notifier<ConversionFlowState> {
  @override
  ConversionFlowState build() => const ConversionFlowState();

  Future<bool> pickBackup() async {
    final PickedBackupFile? picked = await pickBackupFile();
    if (picked == null) return false;
    setBackup(name: picked.name, bytes: picked.bytes);
    return true;
  }

  void setBackup({
    required String name,
    required Uint8List bytes,
    BackupFormat? formatOverride,
  }) {
    final BackupFormat? detected = formatOverride ?? detectBackupFormat(name);
    state = state.copyWith(
      inputBytes: bytes,
      inputName: name,
      sourceFormat: detected,
      clearTarget: true,
      status: ConversionRunStatus.idle,
      clearRunResult: true,
    );
  }

  void setSourceFormat(BackupFormat format) {
    state = state.copyWith(
      sourceFormat: format,
      clearTarget: state.targetFormat == format,
      status: ConversionRunStatus.idle,
      clearRunResult: true,
    );
  }

  void setTargetFormat(BackupFormat format) {
    state = state.copyWith(
      targetFormat: format,
      status: ConversionRunStatus.idle,
      clearRunResult: true,
    );
  }

  void addRepoUrl(String rawUrl) {
    final String trimmed = rawUrl.trim();
    if (trimmed.isEmpty || state.repoUrls.contains(trimmed)) return;
    state = state.copyWith(repoUrls: <String>[...state.repoUrls, trimmed]);
  }

  void removeRepoUrl(String url) {
    state = state.copyWith(
      repoUrls: <String>[
        for (final String existing in state.repoUrls)
          if (existing != url) existing,
      ],
    );
  }

  void setExtensionsText(String text) {
    state = state.copyWith(extensionsText: text);
  }

  void setSourcesText(String text) {
    state = state.copyWith(sourcesText: text);
  }

  void setAcceptPartial(bool value) {
    state = state.copyWith(acceptPartial: value);
  }

  Future<void> runConversion() async {
    if (!state.canRunConversion ||
        state.status == ConversionRunStatus.running) {
      return;
    }
    final Uint8List inputBytes = state.inputBytes!;
    final String inputName = state.inputName!;
    final BackupFormat sourceFormat = state.sourceFormat!;
    final BackupFormat targetFormat = state.targetFormat!;
    final outputName =
        '${p.basenameWithoutExtension(inputName)}_converted${targetFormat.extensions.first}';

    state = state.copyWith(
      status: ConversionRunStatus.running,
      progressCurrent: 0,
      progressTotal: 0,
      progressMessage: 'Starting conversion…',
      clearRunResult: true,
    );

    try {
      if (kIsWeb) {
        await _runViaWebServer(
          inputBytes: inputBytes,
          inputName: inputName,
          sourceFormat: sourceFormat,
          targetFormat: targetFormat,
          outputName: outputName,
        );
      } else {
        await _runLocally(
          inputBytes: inputBytes,
          inputName: inputName,
          sourceFormat: sourceFormat,
          targetFormat: targetFormat,
          outputName: outputName,
        );
      }
    } on Object catch (e) {
      state = state.copyWith(
        status: ConversionRunStatus.failed,
        errorMessage: '$e',
      );
    }
  }

  Future<void> _runViaWebServer({
    required Uint8List inputBytes,
    required String inputName,
    required BackupFormat sourceFormat,
    required BackupFormat targetFormat,
    required String outputName,
  }) async {
    final WebConversionClient client = ref.read(webConversionClientProvider);
    final String jobId = await client.startConversion(
      input: inputBytes,
      inputName: inputName,
      sourceFormat: sourceFormat,
      targetFormat: targetFormat,
      repoUrls: state.repoUrls,
      extensions: state.parsedExtensionIds,
      sources: state.parsedSourceIds,
      acceptPartial: state.acceptPartial,
    );
    try {
      while (true) {
        await Future<void>.delayed(const Duration(milliseconds: 400));
        final ServerConversionJob job = await client.getJob(jobId);
        state = state.copyWith(
          progressCurrent: job.current,
          progressTotal: job.total,
          progressMessage: job.message,
        );
        if (job.status == 'completed') {
          final Uint8List bytes = await client.downloadOutput(jobId);
          state = state.copyWith(
            status: ConversionRunStatus.completed,
            outputBytes: bytes,
            outputName: job.outputName ?? outputName,
            report: ConversionReportSummary.fromJson(
              job.report,
              partialAccepted: job.partialAccepted,
            ),
          );
          return;
        }
        if (job.status == 'failed') {
          state = state.copyWith(
            status: ConversionRunStatus.failed,
            errorMessage: job.error ?? 'Conversion failed on server',
          );
          return;
        }
      }
    } finally {
      unawaited(client.deleteJob(jobId).catchError((Object _) {}));
    }
  }

  Future<void> _runLocally({
    required Uint8List inputBytes,
    required String inputName,
    required BackupFormat sourceFormat,
    required BackupFormat targetFormat,
    required String outputName,
  }) async {
    final ConversionService service = ref.read(conversionServiceProvider);
    final output = _MemoryOutput();
    final Set<String> extensionIds = state.parsedExtensionIds;
    final Set<String> sourceIds = state.parsedSourceIds;
    final selection = CallbackSelectionPort(
      onSelectSources: (SourceSelectionRequest req) async {
        final ExtensionResolution resolution = resolveExtensions(
          req,
          extensionIds: extensionIds,
          sourceIds: sourceIds,
          canAskUser: false,
        );
        return switch (resolution) {
          Picked(:final List<ExtensionEntry> extensions) => extensions,
          NeedsUser() => req.available,
          Fail(:final ExtensionResolutionFailure reason) => throw StateError(
            'Extension selection failed: ${reason.name}',
          ),
        };
      },
      onConfirmMatches: _autoConfirmExactMatches,
      acceptPartial: state.acceptPartial,
    );

    final ConversionResult result = await service.convert(
      ConversionRequest(
        input: inputBytes,
        inputName: inputName,
        sourceFormat: sourceFormat,
        targetFormat: targetFormat,
        repoUrls: state.repoUrls,
        sources: sourceIds,
      ),
      selection: selection,
      output: output,
      onProgress: (int current, int total, String message) {
        state = state.copyWith(
          progressCurrent: current,
          progressTotal: total,
          progressMessage: message,
        );
      },
    );
    state = state.copyWith(
      status: ConversionRunStatus.completed,
      outputBytes: output.bytes,
      outputName: outputName,
      report: ConversionReportSummary.fromReport(
        result.report,
        partialAccepted: result.partialAccepted,
      ),
    );
  }

  Future<String?> saveOutput() async {
    final Uint8List? bytes = state.outputBytes;
    final String? name = state.outputName;
    if (bytes == null || name == null) return null;
    final String? saved = await saveConvertedFile(
      suggestedName: name,
      bytes: bytes,
    );
    if (saved != null) {
      state = state.copyWith(savedLocation: saved);
    }
    return saved;
  }

  void reset() {
    state = const ConversionFlowState();
  }
}

Future<List<MangaMatchConfirmation>> _autoConfirmExactMatches(
  List<String> pluginNames,
  List<SourceMangaData> manga,
  Stream<PluginSearchEvent> Function(String query) onSearch,
  FetchDetails onFetchDetails,
) async {
  final confirmations = <MangaMatchConfirmation>[];
  for (final entry in manga) {
    final allResults = <PluginSearchResult>[];
    final failures = <PluginSearchFailure>[];
    await for (final PluginSearchEvent event in onSearch(entry.details.title)) {
      switch (event) {
        case PluginSearchResults(:final List<PluginSearchResult> results):
          allResults.addAll(results);
        case PluginSearchError(:final PluginSearchFailure failure):
          failures.add(failure);
        case PluginSearchStarted():
          break;
      }
    }
    confirmations.add(
      MangaMatchConfirmation(
        sourceManga: entry,
        confirmedMatch: _uniqueExactTitleMatch(entry.details.title, allResults),
        searchFailures: failures,
      ),
    );
  }
  return confirmations;
}

PluginSearchResult? _uniqueExactTitleMatch(
  String title,
  Iterable<PluginSearchResult> candidates,
) {
  final String? wanted = normalizedChapterTitle(title);
  if (wanted == null) return null;
  final List<PluginSearchResult> exact = candidates
      .where(
        (PluginSearchResult r) => normalizedChapterTitle(r.title) == wanted,
      )
      .take(2)
      .toList();
  return exact.length == 1 ? exact.single : null;
}

final class _MemoryOutput implements ConversionOutput {
  Uint8List? bytes;

  @override
  Future<void> publish(Uint8List data) async {
    bytes = Uint8List.fromList(data);
  }
}

final NotifierProvider<ConversionFlowController, ConversionFlowState>
conversionFlowControllerProvider =
    NotifierProvider<ConversionFlowController, ConversionFlowState>(
      ConversionFlowController.new,
    );
