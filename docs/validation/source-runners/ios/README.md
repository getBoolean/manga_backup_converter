# iOS source-runner validation

Summary of iOS Simulator verification (iOS 26.5 Simulator, Apple-silicon Mac):

- **Embedded JVM (KTD11)**: OpenJDK mobile (`openjdk/mobile` `ad8bb1b0` + patches under `tools/tachi-source-runner/ios/`) with HotSpot Zero interpreter and injected back-edge deadline checks (`BackedgeRewriter`, mechanism A). Mechanism B (JVMTI `StopThread`) was rejected and removed.
- **On-device suites**: Tachi (`source_runners_ios_tachi_test.dart`, JAR + on-device dex2jar APK paths), Paperback + `WKWebViewBrowserPort` (`source_runners_ios_paperback_browser_test.dart`), Aidoku (`source_runners_ios_aidoku_test.dart`, wasm3 + SwiftSoup), and all six conversion directions (`source_runners_ios_test.dart`, incl. kill/relaunch journal resume and backgrounding) pass on simulator.
- **Destination restores**: fresh simulator restores pass for Aidoku 0.9.1, Paperback 0.8.11-r2, and Paperback 0.9 (build 219) across all six conversion directions (no duplicates on refresh; page 5 of 14 resumed accurately; see `../page-numbering.md`).
- **App Store compliance**: see `app-store-compliance.md` and `scripts/ios_package_check.sh`.
- **Open items**: physical iPhone development-signed verification (R14); App Store Connect / TestFlight validation (deferred).
