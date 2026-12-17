# `source_runtime_flutter`

Cross-platform Flutter host for running **Aidoku** (`.aix` / WASM), **Paperback** (QuickJS + WebView), and **Tachiyomi/Mihon** (`.apk` / `.jar`) manga extensions on Android, iOS, Windows, macOS, and Linux.

## Consuming from another Flutter app

Add `source_runtime_flutter` as a git or path dependency in your Flutter app's `pubspec.yaml`:

```yaml
dependencies:
  source_runtime_flutter:
    git:
      url: https://github.com/getBoolean/manga_backup_converter.git
      path: packages/sources/source_runtime_flutter
      ref: main
```

If targeting Linux desktop, also include the `flutter_inappwebview_linux` no-op override (desktop uses `desktop_webview` rather than WPE WebKit):

```yaml
dependency_overrides:
  flutter_inappwebview_linux:
    git:
      url: https://github.com/getBoolean/manga_backup_converter.git
      path: third_party/flutter_inappwebview_linux_stub
      ref: main
```

## Quick start

```dart
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:source_runtime_flutter/source_runtime_flutter.dart';

final navigatorKey = GlobalKey<NavigatorState>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  registerPlatformSourceRuntimeLicenses();

  final supportDir = await getApplicationSupportDirectory();
  final started = await SourceRuntimeHost.start(
    SourceRuntimeHostConfig(
      storageDirectoryPath: p.join(supportDir.path, 'source_runtimes'),
      navigatorKey: navigatorKey,
    ),
  );
  // Pass `navigatorKey` to your MaterialApp / GoRouter so Cloudflare WebView
  // challenges can present cleanly inside the app overlay.
}
```

## Platform prerequisites

- **Android:** `minSdk = 28`, Java 17. If using Tachiyomi/Mihon APK extensions, include `:tachi_source_host` in `android/settings.gradle.kts` pointing to `tools/tachi-source-runner/android`.
- **iOS:** `platform :ios, '15.0'`. Aidoku and Paperback work out of the box via native build hooks; for Tachi on iOS, set `SOURCE_RUNTIME_IOS_JVM_DIR` to a prebuilt `libsourcejvm.a` output directory.
- **Desktop (Windows / macOS / Linux):** Aidoku and Paperback run out of the box; for Cloudflare WebView support and Tachi JVM extensions, bundle or point `webviewManifestPath` / `tachiManifestPath` at the packaged helper and JVM worker.
