# Android source-runner validation

Summary of Android emulator verification (Pixel 9 Pro AVD API 36 x86_64; rooted API 28 x86_64 emulator for Mihon restores):

- **minSdk 28** (KTD19): required for `WebView.setDataDirectorySuffix` in the `:source_runtime` service process alongside the app-process WebView.
- **On-device suites** (`integration_test/source_runners_android_test.dart`): Aidoku (wasm3 + Rust scraper), Paperback (QuickJS-ng + app-process `AndroidWebViewBrowserPort`), Tachi (ART `:source_runtime` service + Binder/SharedMemory transport + service-process WebView), all six conversion directions, background gate, kill/relaunch journal resume, and release APK package checks pass on API 36 emulator.
- **Destination restores**: Aidoku → Mihon and Paperback → Mihon backups restore cleanly on fresh Mihon 0.21.3 (no duplicates on refresh; page 5 of 14 resumed accurately; see `../page-numbering.md`).
- **Tachi Android sizing benchmark**: `u11-benchmark-emulator-api36-pixel9pro-x86_64.json` (cited by `tools/tachi-source-runner/android/src/main/resources/tachi-worker-sizing.json`; provisional until measured on physical ARM64 hardware).
- **Open items**: physical ARM64 release-profile verification (R16); API 28 image with WebView > 69 for offline browser proxy tests.
