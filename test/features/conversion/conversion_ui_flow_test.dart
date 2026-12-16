import 'dart:typed_data';

import 'package:checks/checks.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:manga_backup_core/manga_backup_core.dart';
import 'package:mangabackupconverter/src/features/conversion/application/conversion_flow_controller.dart';
import 'package:mangabackupconverter/src/features/conversion/application/conversion_service.dart';
import 'package:mangabackupconverter/src/routing/router/router.dart';
import 'package:riverpod/misc.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  Widget buildTestApp({
    required ProviderContainer container,
    required ThemeMode themeMode,
  }) => UncontrolledProviderScope(
    container: container,
    child: MaterialApp.router(
      theme: ThemeData.light(),
      darkTheme: ThemeData.dark(),
      themeMode: themeMode,
      routerConfig: createRouter(),
    ),
  );

  testWidgets(
    '4-step routed flow works on desktop (1440px) and mobile (390px)',
    (
      WidgetTester tester,
    ) async {
      for (final (Size size, ThemeMode mode) in const <(Size, ThemeMode)>[
        (Size(1440, 900), ThemeMode.light),
        (Size(390, 844), ThemeMode.dark),
      ]) {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final container = ProviderContainer(
          overrides: <Override>[
            conversionServiceProvider.overrideWithValue(
              ConversionService(
                runtimes: RuntimeRegistry(<DestinationRuntime>[
                  DestinationRuntime.of(
                    SourceEcosystem.aidoku,
                    createLoader: (_) => throw UnimplementedError(),
                  ),
                  DestinationRuntime.of(
                    SourceEcosystem.paperback,
                    createLoader: (_) => throw UnimplementedError(),
                  ),
                ]),
              ),
            ),
          ],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          buildTestApp(container: container, themeMode: mode),
        );
        await tester.pumpAndSettle();

        // Step 1: Backup
        expect(find.text('Select backup file'), findsOneWidget);
        container
            .read(conversionFlowControllerProvider.notifier)
            .setBackup(
              name: 'mihon_2026.tachibk',
              bytes: Uint8List.fromList(<int>[1, 2, 3]),
            );
        await tester.pumpAndSettle();
        expect(find.text('mihon_2026.tachibk'), findsOneWidget);

        await tester.tap(find.text('Continue'));
        await tester.pumpAndSettle();

        // Step 2: Target
        expect(find.text('Choose target format'), findsOneWidget);
        await tester.tap(find.text('Aidoku'));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Continue'));
        await tester.pumpAndSettle();

        // Step 3: Sources
        expect(find.text('Extension repositories'), findsOneWidget);
        await tester.enterText(
          find.byType(TextField).first,
          'https://repos.example.com/aidoku/index.json',
        );
        await tester.tap(find.text('Add'));
        await tester.pumpAndSettle();
        expect(
          find.text('https://repos.example.com/aidoku/index.json'),
          findsOneWidget,
        );
        check(
          container.read(conversionFlowControllerProvider).canRunConversion,
        ).isTrue();
      }
    },
  );

  test('detectBackupFormat identifies supported extensions', () {
    check(detectBackupFormat('library.aib')).isA<Aidoku>();
    check(detectBackupFormat('library.pas4')).isA<Paperback>();
    check(detectBackupFormat('library.tachibk')).isA<Mihon>();
    check(detectBackupFormat('library.tmb')).isA<Tachimanga>();
    check(detectBackupFormat('library.backup')).isA<Mangayomi>();
    check(detectBackupFormat('notes.txt')).isNull();
  });
}
