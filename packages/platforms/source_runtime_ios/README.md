# source_runtime_ios

Embedded interpreter-only JVM (OpenJDK mobile, HotSpot Zero) and Aidoku
runtime admission for iOS source runners (KTD11, KTD23).

- `lib/src/runtime_bindings.g.dart`: FFIgen bindings for the JNI invocation
  interface (`src/include/jni_invoke.h`) and the native dispatcher
  (`src/source_runtime_ios.h`).
- `lib/src/ios_jvm_runtime.dart`: `IosJvmRuntime` (one VM per process;
  operations run on dispatcher-owned threads and complete through
  `NativeCallable.listener`) and `BundledRuntime` (recreates `java.home`
  from the staged package assets).
- `hook/build.dart`: links the dispatcher and, when built,
  `tools/tachi-source-runner/ios/build/out/<sdk>/lib/libsourcejvm.a` into one
  dynamic library code asset for iOS. There are no assets for other OSes.

Regenerate bindings: `dart run tool/ffigen.dart`. Build and stage the runtime:
`tools/tachi-source-runner/ios/README.md`.

## Local Tachi backend (U9)

`IosTachiBackend` (`lib/src/tachi_backend.dart`) mirrors `AndroidTachiBackend`:
it exposes a launcher and `ConversionRuntimeScope` factory that runs the shared
Tachi worker inside the embedded VM (`InVmWorkerProcess`, a native byte channel
instead of a process). The composition root layers `TachiRuntime`
(`tachi_plugin_loader`) over it. Mobile WebViews are served by the shared
`InAppWebViewBrowserPort` (`flutter_inappwebview`).
