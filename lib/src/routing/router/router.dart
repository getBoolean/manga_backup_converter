// Dependencies (e.g. flex_color_scheme) still expose flutter/material types.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:mangabackupconverter/src/features/conversion/presentation/backup_step_page.dart';
import 'package:mangabackupconverter/src/features/conversion/presentation/result_step_page.dart';
import 'package:mangabackupconverter/src/features/conversion/presentation/sources_step_page.dart';
import 'package:mangabackupconverter/src/features/conversion/presentation/target_step_page.dart';
import 'package:mangabackupconverter/src/routing/presentation/routes/setting_details_route.dart';
import 'package:mangabackupconverter/src/routing/presentation/routes/settings_route.dart';

final GlobalKey<NavigatorState> rootNavigatorKey = GlobalKey<NavigatorState>(
  debugLabel: 'root',
);

enum RouteName {
  home(),
  convertTarget(),
  convertSources(),
  convertResult(),
  settings(),
  settingDetails(),
}

final Provider<GoRouter> routerProvider = Provider<GoRouter>(
  (Ref ref) => createRouter(),
);

GoRouter createRouter() {
  return GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: '/',
    routes: <RouteBase>[
      GoRoute(
        path: '/',
        name: RouteName.home.name,
        builder: (BuildContext context, GoRouterState state) =>
            const BackupStepPage(),
        routes: <RouteBase>[
          GoRoute(
            path: 'convert/target',
            name: RouteName.convertTarget.name,
            builder: (BuildContext context, GoRouterState state) =>
                const TargetStepPage(),
          ),
          GoRoute(
            path: 'convert/sources',
            name: RouteName.convertSources.name,
            builder: (BuildContext context, GoRouterState state) =>
                const SourcesStepPage(),
          ),
          GoRoute(
            path: 'convert/result',
            name: RouteName.convertResult.name,
            builder: (BuildContext context, GoRouterState state) =>
                const ResultStepPage(),
          ),
          GoRoute(
            path: 'settings',
            name: RouteName.settings.name,
            builder: (BuildContext context, GoRouterState state) =>
                const SettingsRoute(),
            routes: <RouteBase>[
              GoRoute(
                path: 'settings/:id',
                name: RouteName.settingDetails.name,
                builder: (BuildContext context, GoRouterState state) =>
                    SettingDetailsRoute(id: state.pathParameters['id']),
              ),
            ],
          ),
        ],
      ),
    ],
  );
}
