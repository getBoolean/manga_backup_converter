import 'package:constants/constants.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
// Dependencies (e.g. flex_color_scheme) still expose flutter/material types.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:manga_backup_core/manga_backup_core.dart';
import 'package:mangabackupconverter/src/features/conversion/application/conversion_flow_controller.dart';
import 'package:mangabackupconverter/src/features/conversion/application/conversion_service.dart';
import 'package:mangabackupconverter/src/features/conversion/presentation/widgets/conversion_step_scaffold.dart';
import 'package:mangabackupconverter/src/routing/router/router.dart';
import 'package:source_runtime/source_contracts.dart';

const List<BackupFormat> _targetFormats = <BackupFormat>[
  Aidoku(),
  Paperback(),
  Mihon(),
  Tachimanga(),
];

/// Step 2: Choose the destination backup format.
class TargetStepPage extends ConsumerWidget {
  const TargetStepPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ConversionFlowState state = ref.watch(
      conversionFlowControllerProvider,
    );
    final ConversionFlowController controller = ref.read(
      conversionFlowControllerProvider.notifier,
    );
    final ConversionService service = ref.watch(conversionServiceProvider);
    final ThemeData theme = Theme.of(context);
    final ColorScheme colors = theme.colorScheme;
    final BackupFormat? source = state.sourceFormat;

    return ConversionStepScaffold(
      currentStep: ConversionStep.target,
      title: 'Choose target format',
      subtitle: state.inputName != null && source != null
          ? 'Converting ${state.inputName} (${source.alias})'
          : 'Select a backup file first.',
      includeSourcesStep: state.needsSourcesStep,
      onBack: () => context.goNamed(RouteName.home.name),
      primaryLabel: state.needsSourcesStep ? 'Continue' : 'Convert backup',
      onPrimary: state.hasBackup && state.hasTarget
          ? () {
              if (state.needsSourcesStep) {
                context.goNamed(RouteName.convertSources.name);
              } else {
                context.goNamed(RouteName.convertResult.name);
                controller.runConversion();
              }
            }
          : null,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          for (final BackupFormat target in _targetFormats)
            if (target != source) ...<Widget>[
              _TargetFormatOption(
                format: target,
                isDirect:
                    source != null &&
                    determineStrategy(source, target) is DirectConversion,
                selected: state.targetFormat == target,
                unavailableReason: !kIsWeb && source != null
                    ? _unavailableText(service.unavailable(source, target))
                    : null,
                onSelect: () => controller.setTargetFormat(target),
              ),
              gap12,
            ],
          if (!state.hasBackup)
            Text(
              'Go back to select an input backup file.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
        ],
      ),
    );
  }

  static String? _unavailableText(SourceFailure? failure) => failure?.message;
}

class _TargetFormatOption extends StatelessWidget {
  const _TargetFormatOption({
    required this.format,
    required this.isDirect,
    required this.selected,
    required this.onSelect,
    this.unavailableReason,
  });

  final BackupFormat format;
  final bool isDirect;
  final bool selected;
  final String? unavailableReason;
  final VoidCallback onSelect;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme colors = theme.colorScheme;
    final enabled = unavailableReason == null;

    return InkWell(
      borderRadius: BorderRadiusDirectional.circular(10).resolve(
        Directionality.of(context),
      ),
      onTap: enabled ? onSelect : null,
      child: Container(
        padding: p16,
        decoration: ShapeDecoration(
          color: colors.surfaceContainerLow,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadiusDirectional.circular(10),
            side: BorderSide(
              color: selected ? colors.primary : colors.outlineVariant,
              width: selected ? 1.5 : 1,
            ),
          ),
        ),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Text(
                        _displayName(format),
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: enabled
                              ? colors.onSurface
                              : colors.onSurfaceVariant,
                        ),
                      ),
                      gap8,
                      Text(
                        format.extensions.first,
                        style: GoogleFonts.jetBrainsMono(
                          fontSize: 12,
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                  gap4,
                  Text(
                    unavailableReason ??
                        (isDirect
                            ? 'Direct 1:1 conversion — no extensions needed'
                            : 'Plugin migration using user extension repositories'),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: unavailableReason != null
                          ? colors.error
                          : colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            gap12,
            Icon(
              selected
                  ? Icons.radio_button_checked
                  : Icons.radio_button_unchecked,
              color: selected ? colors.primary : colors.outlineVariant,
            ),
          ],
        ),
      ),
    );
  }

  static String _displayName(BackupFormat f) => switch (f) {
    Aidoku() => 'Aidoku',
    Paperback() => 'Paperback',
    Mihon() => 'Mihon / Tachi',
    Tachimanga() => 'Tachimanga',
    _ => f.alias,
  };
}
