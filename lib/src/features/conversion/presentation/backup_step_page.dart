import 'package:constants/constants.dart';
// Dependencies (e.g. flex_color_scheme) still expose flutter/material types.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:manga_backup_core/manga_backup_core.dart';
import 'package:mangabackupconverter/src/features/conversion/application/conversion_flow_controller.dart';
import 'package:mangabackupconverter/src/features/conversion/presentation/widgets/conversion_step_scaffold.dart';
import 'package:mangabackupconverter/src/routing/router/router.dart';

/// Step 1: Choose an input manga backup file and confirm its format.
class BackupStepPage extends ConsumerWidget {
  const BackupStepPage({super.key});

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

    return ConversionStepScaffold(
      currentStep: ConversionStep.backup,
      title: 'Select backup file',
      subtitle: 'Choose an Aidoku, Paperback, Mihon, Tachimanga, or Mangayomi backup to convert.',
      includeSourcesStep: state.needsSourcesStep,
      primaryLabel: 'Continue',
      onPrimary: state.hasBackup
          ? () => context.goNamed(RouteName.convertTarget.name)
          : null,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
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
                if (state.inputName == null) ...<Widget>[
                  Text(
                    'No backup selected',
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: colors.onSurface,
                    ),
                  ),
                  gap8,
                  Text(
                    'Supported extensions: .aib, .pas4, .tachibk, .proto.gz, .tmb, .backup',
                    style: GoogleFonts.jetBrainsMono(
                      fontSize: 12,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ] else ...<Widget>[
                  Text(
                    state.inputName!,
                    style: GoogleFonts.jetBrainsMono(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: colors.onSurface,
                    ),
                  ),
                  gap4,
                  Text(
                    '${_formatBytes(state.inputBytes?.length ?? 0)}'
                    '${state.sourceFormat != null ? ' · ${state.sourceFormat!.alias}' : ' · format not recognized'}',
                    style: GoogleFonts.jetBrainsMono(
                      fontSize: 12,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
                gap16,
                OutlinedButton.icon(
                  onPressed: controller.pickBackup,
                  icon: const Icon(Icons.upload_file_outlined),
                  label: Text(
                    state.inputName == null
                        ? 'Choose backup file'
                        : 'Choose a different file',
                  ),
                ),
              ],
            ),
          ),
          if (state.inputName != null) ...<Widget>[
            gap24,
            Text(
              'Source format',
              style: theme.textTheme.titleSmall?.copyWith(
                color: colors.onSurface,
              ),
            ),
            gap8,
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                for (final BackupFormat fmt in BackupFormat.values)
                  ChoiceChip(
                    label: Text(
                      fmt.alias,
                      style: GoogleFonts.jetBrainsMono(fontSize: 12),
                    ),
                    selected: state.sourceFormat == fmt,
                    onSelected: (_) => controller.setSourceFormat(fmt),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  static String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
}
