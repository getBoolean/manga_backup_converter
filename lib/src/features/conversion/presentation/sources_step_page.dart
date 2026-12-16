import 'package:constants/constants.dart';
// Dependencies (e.g. flex_color_scheme) still expose flutter/material types.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:mangabackupconverter/src/features/conversion/application/conversion_flow_controller.dart';
import 'package:mangabackupconverter/src/features/conversion/presentation/widgets/conversion_step_scaffold.dart';
import 'package:mangabackupconverter/src/routing/router/router.dart';

/// Step 3: Enter extension repository URLs and optional source filters.
class SourcesStepPage extends HookConsumerWidget {
  const SourcesStepPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ConversionFlowState state = ref.watch(
      conversionFlowControllerProvider,
    );
    final ConversionFlowController controller = ref.read(
      conversionFlowControllerProvider.notifier,
    );
    final TextEditingController repoInput = useTextEditingController();
    final TextEditingController extInput = useTextEditingController(
      text: state.extensionsText,
    );
    final TextEditingController srcInput = useTextEditingController(
      text: state.sourcesText,
    );
    final ThemeData theme = Theme.of(context);
    final ColorScheme colors = theme.colorScheme;

    void addRepo() {
      controller.addRepoUrl(repoInput.text);
      repoInput.clear();
    }

    return ConversionStepScaffold(
      currentStep: ConversionStep.sources,
      title: 'Extension repositories',
      subtitle:
          'Add one or more extension repository URLs for ${state.targetFormat?.alias ?? 'the target format'}. The app ships no default repositories.',
      includeSourcesStep: true,
      onBack: () => context.goNamed(RouteName.convertTarget.name),
      primaryLabel: 'Convert backup',
      onPrimary: state.canRunConversion
          ? () {
              context.goNamed(RouteName.convertResult.name);
              controller.runConversion();
            }
          : null,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: TextField(
                  controller: repoInput,
                  style: GoogleFonts.jetBrainsMono(fontSize: 13),
                  decoration: const InputDecoration(
                    labelText: 'Repository URL',
                    hintText: 'https://example.org/index.json',
                    border: OutlineInputBorder(),
                  ),
                  onSubmitted: (_) => addRepo(),
                ),
              ),
              gap12,
              OutlinedButton(
                onPressed: addRepo,
                child: const Text('Add'),
              ),
            ],
          ),
          gap16,
          if (state.repoUrls.isEmpty)
            Container(
              padding: p16,
              decoration: ShapeDecoration(
                color: colors.surfaceContainerLow,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadiusDirectional.circular(10),
                  side: BorderSide(color: colors.outlineVariant),
                ),
              ),
              child: Text(
                'Add at least one repository URL to continue.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            )
          else
            DecoratedBox(
              decoration: ShapeDecoration(
                color: colors.surfaceContainerLow,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadiusDirectional.circular(10),
                  side: BorderSide(color: colors.outlineVariant),
                ),
              ),
              child: Column(
                children: <Widget>[
                  for (int i = 0; i < state.repoUrls.length; i++) ...<Widget>[
                    if (i > 0) Divider(height: 1, color: colors.outlineVariant),
                    ListTile(
                      title: Text(
                        state.repoUrls[i],
                        style: GoogleFonts.jetBrainsMono(fontSize: 12.5),
                      ),
                      trailing: IconButton(
                        tooltip: 'Remove repository',
                        onPressed: () =>
                            controller.removeRepoUrl(state.repoUrls[i]),
                        icon: const Icon(Icons.close),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          gap24,
          TextField(
            controller: extInput,
            style: GoogleFonts.jetBrainsMono(fontSize: 13),
            decoration: const InputDecoration(
              labelText: 'Extension IDs (optional)',
              hintText: 'en.weebcentral, multi.mangadex',
              helperText:
                  'Comma-separated; leave empty to use all matching extensions',
              border: OutlineInputBorder(),
            ),
            onChanged: controller.setExtensionsText,
          ),
          gap16,
          TextField(
            controller: srcInput,
            style: GoogleFonts.jetBrainsMono(fontSize: 13),
            decoration: const InputDecoration(
              labelText: 'Source IDs (optional)',
              hintText: 'WeebCentral, MangaDex',
              helperText: 'Comma-separated runtime source IDs',
              border: OutlineInputBorder(),
            ),
            onChanged: controller.setSourcesText,
          ),
          gap16,
          SwitchListTile(
            contentPadding: EdgeInsetsDirectional.zero,
            title: const Text('Accept partial conversion'),
            subtitle: Text(
              'Publish the converted backup even if some manga or chapters remain unresolved.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
            value: state.acceptPartial,
            onChanged: controller.setAcceptPartial,
          ),
        ],
      ),
    );
  }
}
