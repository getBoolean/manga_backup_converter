import 'package:flutter/foundation.dart';
// Dependencies (e.g. flex_color_scheme) still expose flutter/material types.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:mangabackupconverter/app.dart';
import 'package:mangabackupconverter/src/features/conversion/application/conversion_bootstrap_stub.dart'
    if (dart.library.io) 'package:mangabackupconverter/src/features/conversion/application/conversion_bootstrap_io.dart';
import 'package:mangabackupconverter/src/features/conversion/application/source_runtime_licenses_stub.dart'
    if (dart.library.ffi) 'package:mangabackupconverter/src/features/conversion/application/source_runtime_licenses_ffi.dart';
import 'package:mangabackupconverter/src/features/initialization/presentation/app_startup_widget.dart';
import 'package:riverpod/misc.dart' show Override;

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // * Register error handlers. For more info, see:
  // * https://docs.flutter.dev/testing/errors
  registerErrorHandlers();
  initLogger();
  registerPlatformSourceRuntimeLicenses();
  // ignore: do_not_use_environment
  if (const String.fromEnvironment('USE_PATH_URL_STRATEGY') == 'true') {
    usePathUrlStrategy();
  }
  final List<Override> conversionOverrides =
      await startPlatformConversionOverrides();

  runApp(
    ProviderScope(
      overrides: conversionOverrides,
      child: AppStartupWidget(onLoaded: (BuildContext context) => const App()),
    ),
  );
}

/// Source: Flutter Foundations course by CodeWithAndrea
void registerErrorHandlers() {
  // * Show some error UI if any uncaught exception happens
  FlutterError.onError = (FlutterErrorDetails details) {
    FlutterError.presentError(details);
    debugPrint(details.toString());
  };
  // * Handle errors from the underlying platform/OS
  PlatformDispatcher.instance.onError = (Object error, StackTrace stackTrace) {
    debugPrint(error.toString());

    return true;
  };
  // * Show some error UI when any widget in teh app fails to build
  ErrorWidget.builder = (FlutterErrorDetails details) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        appBar: AppBar(
          title: const Text('An error occurred'),
          backgroundColor: Colors.red,
        ),
        // Body with the error message and button to restart the app
        body: SingleChildScrollView(
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                const SizedBox(height: 16),
                Text(
                  details.exceptionAsString(),
                  style: const TextStyle(color: Colors.red),
                ),
                const SizedBox(height: 16),
                const Text(
                  'Restart the app to continue.',
                  style: TextStyle(
                    color: Colors.red,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  };
}

void initLogger() {
  if (kDebugMode) {
    Logger.root.level = Level.FINE;
  }
  Logger.root.onRecord.listen((LogRecord record) {
    if (kDebugMode) {
      print('${record.level.name}: ${record.time}: ${record.message}');
    }
    // TODO: Handle production logging
  });
}
