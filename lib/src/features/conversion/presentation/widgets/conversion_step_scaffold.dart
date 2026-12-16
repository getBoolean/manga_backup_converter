import 'package:constants/constants.dart';
// Dependencies (e.g. flex_color_scheme) still expose flutter/material types.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:mangabackupconverter/src/routing/router/router.dart';

/// Labels for the 4 routed conversion wizard steps.
enum ConversionStep {
  backup(1, 'Backup'),
  target(2, 'Target'),
  sources(3, 'Sources'),
  result(4, 'Convert');

  const ConversionStep(this.number, this.label);

  final int number;
  final String label;
}

/// Shared layout shell for the 4 routed conversion step pages (Option 1):
/// - AppBar with Fraunces display title and quiet Settings action
/// - Responsive top step indicator (horizontal steps on wide screens,
///   compact `Step N of M` header on phones)
/// - Centered single-task body (`maxWidth: 680`)
/// - Pinned bottom Back / primary action bar
class ConversionStepScaffold extends StatelessWidget {
  const ConversionStepScaffold({
    required this.currentStep,
    required this.title,
    required this.subtitle,
    required this.body,
    required this.includeSourcesStep,
    this.onBack,
    this.primaryLabel,
    this.onPrimary,
    this.primaryBusy = false,
    super.key,
  });

  final ConversionStep currentStep;
  final String title;
  final String subtitle;
  final Widget body;
  final bool includeSourcesStep;
  final VoidCallback? onBack;
  final String? primaryLabel;
  final VoidCallback? onPrimary;
  final bool primaryBusy;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme colors = theme.colorScheme;
    final visibleSteps = <ConversionStep>[
      ConversionStep.backup,
      ConversionStep.target,
      if (includeSourcesStep) ConversionStep.sources,
      ConversionStep.result,
    ];
    final int activeIndex = visibleSteps.indexOf(currentStep);

    return Scaffold(
      backgroundColor: colors.surface,
      appBar: AppBar(
        backgroundColor: colors.surface,
        surfaceTintColor: Colors.transparent,
        title: Text(
          'Manga Backup Converter',
          style: GoogleFonts.fraunces(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: colors.onSurface,
          ),
        ),
        actions: <Widget>[
          IconButton(
            tooltip: 'Settings',
            onPressed: () => context.pushNamed(RouteName.settings.name),
            icon: const Icon(Icons.settings_outlined),
          ),
          gap8,
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(48),
          child: Container(
            width: double.infinity,
            decoration: BoxDecoration(
              border: BorderDirectional(
                top: BorderSide(color: colors.outlineVariant),
                bottom: BorderSide(color: colors.outlineVariant),
              ),
            ),
            padding: const EdgeInsetsDirectional.symmetric(
              horizontal: 16,
              vertical: 12,
            ),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 680),
                child: LayoutBuilder(
                  builder: (BuildContext context, BoxConstraints constraints) {
                    if (constraints.maxWidth < 520) {
                      return Row(
                        children: <Widget>[
                          Text(
                            'Step ${activeIndex + 1} of ${visibleSteps.length}',
                            style: GoogleFonts.jetBrainsMono(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: colors.primary,
                            ),
                          ),
                          gap8,
                          Text(
                            '· ${currentStep.label}',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ],
                      );
                    }
                    return Row(
                      children: <Widget>[
                        for (
                          int i = 0;
                          i < visibleSteps.length;
                          i++
                        ) ...<Widget>[
                          if (i > 0)
                            Expanded(
                              child: Container(
                                height: 1,
                                margin: ph12,
                                color: i <= activeIndex
                                    ? colors.primary
                                    : colors.outlineVariant,
                              ),
                            ),
                          _StepItem(
                            index: i + 1,
                            label: visibleSteps[i].label,
                            isActive: i == activeIndex,
                            isCompleted: i < activeIndex,
                          ),
                        ],
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: <Widget>[
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsetsDirectional.symmetric(
                  horizontal: 16,
                  vertical: 24,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 680),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        Text(
                          title,
                          style: GoogleFonts.fraunces(
                            fontSize: 26,
                            fontWeight: FontWeight.w700,
                            color: colors.onSurface,
                          ),
                        ),
                        gap8,
                        Text(
                          subtitle,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                        gap24,
                        body,
                      ],
                    ),
                  ),
                ),
              ),
            ),
            if (onBack != null || primaryLabel != null)
              Container(
                decoration: BoxDecoration(
                  color: colors.surface,
                  border: BorderDirectional(
                    top: BorderSide(color: colors.outlineVariant),
                  ),
                ),
                padding: const EdgeInsetsDirectional.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 680),
                    child: Row(
                      children: <Widget>[
                        if (onBack != null)
                          OutlinedButton(
                            onPressed: primaryBusy ? null : onBack,
                            child: const Text('Back'),
                          ),
                        const Spacer(),
                        if (primaryLabel != null)
                          FilledButton(
                            onPressed: primaryBusy ? null : onPrimary,
                            child: primaryBusy
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : Text(primaryLabel!),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _StepItem extends StatelessWidget {
  const _StepItem({
    required this.index,
    required this.label,
    required this.isActive,
    required this.isCompleted,
  });

  final int index;
  final String label;
  final bool isActive;
  final bool isCompleted;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = Theme.of(context).colorScheme;
    final Color foreground = isActive
        ? colors.primary
        : isCompleted
        ? colors.onSurface
        : colors.onSurfaceVariant;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(
          isCompleted ? '✓' : '$index',
          style: GoogleFonts.jetBrainsMono(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: foreground,
          ),
        ),
        gap8,
        Text(
          label,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            fontWeight: isActive ? FontWeight.w700 : FontWeight.w400,
            color: foreground,
          ),
        ),
      ],
    );
  }
}
