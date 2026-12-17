library;

import 'package:flex_color_scheme/flex_color_scheme.dart';
// Dependencies (e.g. flex_color_scheme) still expose flutter/material types.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:mangabackupconverter/src/features/settings/application/settings_service.dart';
import 'package:mangabackupconverter/src/features/settings/data/dto/settings.dart';
import 'package:mangabackupconverter/src/features/settings/presentation/widgets/app_settings.dart';
import 'package:mangabackupconverter/src/routing/presentation/widgets/router_widget.dart';

/// The main app widget at the root of the widget tree.
class App extends ConsumerWidget {
  const App({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final Settings settings = ref.watch(settingsServiceProvider);

    return RouterWidget(
      builder: (BuildContext context, RouterConfig<Object> router) {
        return AppSettings(
          settings: settings,
          child: MaterialApp.router(
            debugShowCheckedModeBanner: false,
            title: 'Manga Backup Converter',
            routerConfig: router,
            restorationScopeId: 'app',
            theme: FlexThemeData.light(
              colors: settings.lightTheme.light,
              surfaceMode: FlexSurfaceMode.levelSurfacesLowScaffold,
              blendLevel: 7,
              subThemesData: const FlexSubThemesData(
                blendOnLevel: 10,
                useMaterial3Typography: true,
                useM2StyleDividerInM3: true,
                alignedDropdown: true,
                useInputDecoratorThemeInDialogs: true,
                defaultRadius: 6,
                cardRadius: 10,
                dialogRadius: 10,
                bottomSheetRadius: 10,
              ),
              visualDensity: FlexColorScheme.comfortablePlatformDensity,
              swapLegacyOnMaterial3: true,
              fontFamily: GoogleFonts.notoSans().fontFamily,
            ),
            darkTheme: FlexThemeData.dark(
              colors: settings.darkTheme.dark,
              surfaceMode: FlexSurfaceMode.levelSurfacesLowScaffold,
              blendLevel: 13,
              subThemesData: const FlexSubThemesData(
                blendOnLevel: 20,
                useMaterial3Typography: true,
                useM2StyleDividerInM3: true,
                alignedDropdown: true,
                useInputDecoratorThemeInDialogs: true,
                defaultRadius: 6,
                cardRadius: 10,
                dialogRadius: 10,
                bottomSheetRadius: 10,
              ),
              visualDensity: FlexColorScheme.comfortablePlatformDensity,
              swapLegacyOnMaterial3: true,
              fontFamily: GoogleFonts.notoSans().fontFamily,
            ),
            themeMode: settings.themeType.toThemeMode(),
          ),
        );
      },
    );
  }
}
