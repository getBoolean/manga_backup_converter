# Linux desktop verification under WSLg

Tested commit `d4da60cbf5e38075abf4f1deee3fb0bbea4fdefe` from a Linux filesystem copy with the pinned QuickJS and wasm3 submodules. The host was Ubuntu 22.04.5 x86-64 under WSL 3.0.5.0, WSLg 1.0.79, WebKitGTK 2.50.4, Flutter 3.50.0, Dart 3.14.0 and the project's SHA-256-verified Corretto 21.0.13.1. The tests used the WSLg display and the repository lockfiles.

| Check | Result |
|---|---|
| Flutter Linux release application | Built with `flutter build linux --release --no-pub`. Launched the binary with fresh app directories on WSLg X11. X11 reported its PID-owned 1280 × 720 window as viewable. |
| Native WebKitGTK helper | Debug and release builds succeeded. All 12 Rust tests passed. A visible helper session showed local HTML, evaluated its heading text, hid the window, closed the session and exited successfully. |
| Six conversion directions | All six WeebCentral replay cases passed in `six_directions_replay_test.dart`. The tests used captured site responses and the actual Aidoku, Paperback and Tachi destination runtimes. |
| CLI composition | The Tachi two-repository, single-worker case passed. The separate Paperback MangaFire replay failed at the assertion that a browser session had opened for MangaFire. Its configuration requests offline mode, which this backend rejects at startup. |
| Checked-in desktop_webview Dart package suite | 11 passed, 6 skipped, 85 failed. Eighty failures explicitly reported unsupported offline mode. Five reported a null assertion failure. |
| BrowserPort contract diagnostic | In a disposable test copy, changed only the harness's offline flag to false and ran the contract against its loopback fixtures through WSLg. 53 passed, 1 skipped, 2 failed. The file redirect timed out after two minutes and returned cancellation during teardown. A page-start message arrived from the top frame only, while the test also expected the same-origin child. The skipped case required an absent display. This run did not exercise offline network enforcement. |
| Packaged CLI | Packaging completed. All 627 manifest entries matched. Licence checks, CLI help and the bundled JRE version check passed. The host's pre-existing system Java was visible on the smoke harness's scrubbed PATH. A direct packaged runtime check reported protocol 1.3 from both bundled workers and no WebView engine or evaluation result. |

The release Flutter executable SHA-256 was `b8b78f0577f1653ec40f7fa6b6909d419cd2812172ca008d4d75bd018f83c1a4`. The release WebView helper SHA-256 was `d2a4456bc1194cbd2f359d3300653174feb187a9c1a8653b921d546123d9a944`. Source-site responses in the conversion tests were replayed. Live MangaFire and destination-app restores remain unverified by this run.

The packaged smoke harness recorded 8 passes and 4 failures. Its normal runtime-check child remained alive for over 120 seconds after emitting the report and was terminated for this test. The receipt's exit -15 reflects that intervention. Both process-cleanup assertions found zero surviving worker PIDs but required three workers to have started. Only the JVM and Paperback workers had started.
