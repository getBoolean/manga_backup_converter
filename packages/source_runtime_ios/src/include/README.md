# JNI header subset

`jni_invoke.h` declares only the ABI-stable JNI Invocation Interface subset
consumed by `tool/ffigen.dart` (`JavaVM`, `JNIInvokeInterface_`,
`JavaVMInitArgs`, `JavaVMOption`, `JNI_CreateJavaVM`, `JNI_GetCreatedJavaVMs`,
`JNI_GetDefaultJavaVMInitArgs`).

When building with the embedded Zero JVM (`SRT_HAS_JVM=1`), `hook/build.dart`
includes the full `jni.h` and `jni_md.h` emitted by
`tools/tachi-source-runner/ios/scripts/build_runtime.sh` under
`tools/tachi-source-runner/ios/build/out/<sdk>/include/`.
