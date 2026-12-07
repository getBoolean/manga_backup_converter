# Desktop source-runner validation

Summary of desktop local verification (Windows 11 x64, macOS 27 arm64, WSL2 Linux):

- **All six conversion directions** (Paperback, Aidoku, Mihon) verified via replayed captures and packaged CLI smoke tests on Windows, macOS, and WSLg Linux.
- **Tachi KTD25 sizing benchmarks** (cited by `tools/tachi-source-runner/src/main/resources/tachi-worker-sizing.json` and checked by `tool/check_benchmark_results.dart`):
  - `benchmark-windows-11-2026-11-20-idle.json` — idle Windows 11 measurements for operation deadline, cancel/shutdown grace, and pool sizing.
  - `benchmark-windows-11.json` — loaded Windows 11 measurement for `maxStartupToHandshakeMs`.
  - `browser-close-windows-2026-11-22.json` — idle Windows 11 WebView2 close latency (`p99BrowserCloseMs`).
  - `benchmark-macos-27.json` — idle macOS 27 arm64 measurements.
- **Open items**: live Tachi Cloudflare challenge (never triggered on live site); MangaFire on macOS/Linux; 3 declared Linux WebKitGTK failures documented in `docs/source-runners.md`.
