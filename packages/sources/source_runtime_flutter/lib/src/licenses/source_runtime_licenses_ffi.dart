import 'package:flutter/foundation.dart';
import 'package:source_runtime_android/source_runtime_android.dart' as android;
import 'package:source_runtime_ios/source_runtime_ios.dart' as ios;

/// Registers the platform's bundled third-party runtime notices with Flutter's
/// `LicenseRegistry` (iOS embedded runtime GPL notices & generated notices,
/// Android generated notices). Call once at app startup (e.g. in `main()`).
void registerPlatformSourceRuntimeLicenses() {
  switch (defaultTargetPlatform) {
    case TargetPlatform.iOS:
      ios.registerSourceRuntimeLicenses();
    case TargetPlatform.android:
      android.registerSourceRuntimeLicenses();
    default:
      break;
  }
}
