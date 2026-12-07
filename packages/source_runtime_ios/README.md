# source_runtime_ios

Embedded interpreter-only JVM (OpenJDK mobile, HotSpot Zero) and WKWebView
bindings for iOS source runners. This is the U16 feasibility-gate package
(KTD11, KTD13, KTD23).

- `lib/src/runtime_bindings.g.dart`: FFIgen bindings for the JNI invocation
  interface (`src/include/jni_invoke.h`) and the native dispatcher + WKWebView
  C bridge (`src/source_runtime_ios.h`, `src/webkit_bridge.m`).
- `lib/src/wkwebview_browser_port.dart`: `WKWebViewBrowserPort`, the
  `BrowserPort` (KTD13, KTD20) over WKWebView, backed by `src/webkit_bridge.m`:
  a non-persistent `WKWebsiteDataStore` per session (sources never share one;
  close deletes and verifies), WebKit calls on the platform thread through
  `runOnPlatformThread` (the root isolate is on that thread in Flutter 3.50),
  Objective-C navigation/script-message/sheet-dismissal delegates reporting
  events via `NativeCallable.listener`, document-start `WKUserScript`s in every
  frame, script errors as `BrowserScriptError`, http(s)-only navigation enforced
  at the port and in the navigation delegate, visible interaction as a presented
  sheet, backgrounding (KTD12), and an offline content rule list for tests.
  Paperback `executeInWebView` and U9's Tachi `android.webkit` translation both
  reach it through `BrowserReverseBridge`.
- `lib/src/ios_jvm_runtime.dart`: `IosJvmRuntime` (one VM per process;
  operations run on dispatcher-owned threads and complete through
  `NativeCallable.listener`) and `BundledRuntime` (recreates `java.home`
  from the staged package assets).
- `hook/build.dart`: links the dispatcher, the ObjC trampolines and, when it
  is built, `tools/tachi-source-runner/ios/build/out/<sdk>/lib/libsourcejvm.a`
  into one framework for iOS. There are no assets for other OSes.

Regenerate bindings: `dart run tool/ffigen.dart`. Build and stage the
runtime: `tools/tachi-source-runner/ios/README.md`. There are no platform
channels.

## Local Tachi backend (U9)

`IosTachiBackend` (`lib/src/tachi_backend.dart`) mirrors `AndroidTachiBackend`:
it exposes a launcher and `ConversionRuntimeScope` factory that runs the shared
Tachi worker inside the embedded VM (`InVmWorkerProcess`, a native byte channel
instead of a process). The composition root layers `TachiRuntime`
(`tachi_plugin_loader`) over it. Stage the payload with
`tools/tachi-source-runner/ios/scripts/stage_runtime.sh <sdk> [--gate] [--test]`;
evidence and decisions are in `docs/validation/source-runners/ios/README.md`.
