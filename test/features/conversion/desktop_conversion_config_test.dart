@TestOn('vm')
library;

import 'dart:io';

import 'package:checks/checks.dart';
import 'package:flutter_test/flutter_test.dart' show TestOn, test;
import 'package:manga_backup_core/manga_backup_core.dart';
import 'package:mangabackupconverter/src/features/conversion/application/conversion_composition.dart';
import 'package:mangabackupconverter/src/features/conversion/application/conversion_service.dart';
import 'package:riverpod/misc.dart' show Override;
import 'package:riverpod/riverpod.dart';
import 'package:source_runtime/source_contracts.dart';

void main() {
  test(
    'DesktopSourceRuntimes starts on desktop and wires Aidoku, Paperback, and Tachi',
    () async {
      final Directory tmp = Directory.systemTemp.createTempSync(
        'desktop_runtimes_test_',
      );
      try {
        final SourceOutcome<DesktopSourceRuntimes> started =
            await DesktopSourceRuntimes.start(
              DesktopConversionConfig(
                storageRoot: tmp,
                interactionTimeout: const Duration(seconds: 30),
                interactive: false,
              ),
            );
        check(started).isA<SourceSuccess<DesktopSourceRuntimes>>();
        final DesktopSourceRuntimes runtimes = started.valueOrNull!;
        try {
          final container = ProviderContainer(
            overrides: <Override>[desktopConversionServiceOverride(runtimes)],
          );
          try {
            final ConversionService service = container.read(
              conversionServiceProvider,
            );
            // Aidoku and Paperback are available immediately on desktop.
            check(service.unavailable(const Mihon(), const Aidoku())).isNull();
            check(
              service.unavailable(const Mihon(), const Paperback()),
            ).isNull();
            // Tachi is registered (either available when staged or a typed
            // RuntimeUnavailableFailure when no tachi-runtime.json is present).
            final SourceFailure? tachiStatus = service.unavailable(
              const Aidoku(),
              const Mihon(),
            );
            if (tachiStatus != null) {
              check(tachiStatus).isA<RuntimeUnavailableFailure>();
            }
          } finally {
            container.dispose();
          }
        } finally {
          await runtimes.close();
        }
      } finally {
        tmp.deleteSync(recursive: true);
      }
    },
  );
}
