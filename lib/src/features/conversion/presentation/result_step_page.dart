import 'package:constants/constants.dart';
// Dependencies (e.g. flex_color_scheme) still expose flutter/material types.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:mangabackupconverter/src/features/conversion/application/conversion_flow_controller.dart';
import 'package:mangabackupconverter/src/features/conversion/presentation/widgets/conversion_step_scaffold.dart';
import 'package:mangabackupconverter/src/routing/router/router.dart';

/// Step 4: Live conversion progress, completion report, and output download.
class ResultStepPage extends ConsumerWidget {
  const ResultStepPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ConversionFlowState state = ref.watch(
      conversionFlowControllerProvider,
    );
    final ConversionFlowController controller = ref.read(
      conversionFlowControllerProvider.notifier,
    );
    final ThemeData theme = Theme.of(context);
    final ColorScheme colors = theme.colorScheme;
    final isRunning = state.status == ConversionRunStatus.running;
    final isDone = state.status == ConversionRunStatus.completed;
    final isFailed = state.status == ConversionRunStatus.failed;

    return ConversionStepScaffold(
      currentStep: ConversionStep.result,
      title: isDone
          ? 'Conversion complete'
          : isFailed
          ? 'Conversion failed'
          : 'Converting backup',
      subtitle: state.inputName != null && state.targetFormat != null
          ? '${state.inputName} → ${state.targetFormat!.alias}'
          : 'Review progress and save the converted backup.',
      includeSourcesStep: state.needsSourcesStep,
      primaryBusy: isRunning,
      onBack: isRunning
          ? null
          : () => context.goNamed(
              state.needsSourcesStep
                  ? RouteName.convertSources.name
                  : RouteName.convertTarget.name,
            ),
      primaryLabel: isDone
          ? 'Save converted backup'
          : isFailed
          ? 'Try again'
          : state.status == ConversionRunStatus.idle
          ? 'Convert backup'
          : 'Converting…',
      onPrimary: isDone
          ? controller.saveOutput
          : (isFailed || state.status == ConversionRunStatus.idle) &&
                state.canRunConversion
          ? controller.runConversion
          : null,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (isRunning) ...<Widget>[
            Container(
              padding: p24,
              decoration: ShapeDecoration(
                color: colors.surfaceContainerLow,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadiusDirectional.circular(10),
                  side: BorderSide(color: colors.outlineVariant),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  LinearProgressIndicator(
                    value: state.progressTotal > 0
                        ? state.progressCurrent / state.progressTotal
                        : null,
                  ),
                  gap16,
                  Text(
                    state.progressMessage.isEmpty
                        ? 'Working…'
                        : state.progressMessage,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colors.onSurface,
                    ),
                  ),
                  if (state.progressTotal > 0) ...<Widget>[
                    gap4,
                    Text(
                      '${state.progressCurrent} / ${state.progressTotal}',
                      style: GoogleFonts.jetBrainsMono(
                        fontSize: 12,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
          if (isFailed) ...<Widget>[
            Container(
              padding: p24,
              decoration: ShapeDecoration(
                color: colors.surfaceContainerLow,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadiusDirectional.circular(10),
                  side: BorderSide(color: colors.error),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    'Could not complete conversion',
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: colors.error,
                    ),
                  ),
                  gap8,
                  SelectableText(
                    state.errorMessage ?? 'Unknown error',
                    style: GoogleFonts.jetBrainsMono(
                      fontSize: 12.5,
                      color: colors.onSurface,
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (isDone) ...<Widget>[
            Container(
              padding: p24,
              decoration: ShapeDecoration(
                color: colors.surfaceContainerLow,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadiusDirectional.circular(10),
                  side: BorderSide(color: colors.outlineVariant),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    state.outputName ?? 'converted_backup',
                    style: GoogleFonts.jetBrainsMono(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: colors.onSurface,
                    ),
                  ),
                  if (state.savedLocation != null) ...<Widget>[
                    gap4,
                    Text(
                      'Saved to ${state.savedLocation}',
                      style: GoogleFonts.jetBrainsMono(
                        fontSize: 12,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                  if (state.report != null) ...<Widget>[
                    gap16,
                    Wrap(
                      spacing: 16,
                      runSpacing: 12,
                      children: <Widget>[
                        _ReportMetric(
                          label: 'Transferred',
                          value: '${state.report!.transferred}',
                        ),
                        _ReportMetric(
                          label: 'Unresolved',
                          value: '${state.report!.unresolved}',
                        ),
                        _ReportMetric(
                          label: 'Excluded',
                          value: '${state.report!.excluded}',
                        ),
                        _ReportMetric(
                          label: 'Unrepresentable',
                          value: '${state.report!.unrepresentable}',
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            gap16,
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton(
                onPressed: () {
                  controller.reset();
                  context.goNamed(RouteName.home.name);
                },
                child: const Text('Convert another backup'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ReportMetric extends StatelessWidget {
  const _ReportMetric({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(
          value,
          style: GoogleFonts.jetBrainsMono(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: colors.onSurface,
          ),
        ),
        Text(
          label,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: colors.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}
