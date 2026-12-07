// Minimal JNI Invocation Interface subset for FFIgen (`tool/ffigen.dart`).
//
// Declares only the ABI-stable Invocation Interface types, functions, and
// constants that Dart calls directly (`JNI_CreateJavaVM`,
// `JNI_GetCreatedJavaVMs`, `JNI_GetDefaultJavaVMInitArgs`, `JavaVM`,
// `JNIInvokeInterface_`, `JavaVMInitArgs`, `JavaVMOption`).
//
// Native C compilation (`hook/build.dart` when `SRT_HAS_JVM=1`) includes the
// full `jni.h` and `jni_md.h` produced by `tools/tachi-source-runner/ios`
// under `build/out/<sdk>/include/`.
#ifndef SOURCE_RUNTIME_IOS_JNI_INVOKE_H
#define SOURCE_RUNTIME_IOS_JNI_INVOKE_H

#ifdef __cplusplus
extern "C" {
#endif

typedef int jint;
typedef jint jsize;
typedef unsigned char jboolean;

#define JNI_OK 0
#define JNI_EDETACHED (-2)
#define JNI_VERSION_21 0x00150000

struct JNIInvokeInterface_;
struct JavaVM_;

typedef const struct JNIInvokeInterface_ *JavaVM;

typedef struct JavaVMOption {
  char *optionString;
  void *extraInfo;
} JavaVMOption;

typedef struct JavaVMInitArgs {
  jint version;
  jint nOptions;
  JavaVMOption *options;
  jboolean ignoreUnrecognized;
} JavaVMInitArgs;

struct JNIInvokeInterface_ {
  void *reserved0;
  void *reserved1;
  void *reserved2;
  jint (*DestroyJavaVM)(JavaVM *vm);
  jint (*AttachCurrentThread)(JavaVM *vm, void **penv, void *args);
  jint (*DetachCurrentThread)(JavaVM *vm);
  jint (*GetEnv)(JavaVM *vm, void **penv, jint version);
  jint (*AttachCurrentThreadAsDaemon)(JavaVM *vm, void **penv, void *args);
};

struct JavaVM_ {
  const struct JNIInvokeInterface_ *functions;
};

jint JNI_GetDefaultJavaVMInitArgs(void *args);
jint JNI_CreateJavaVM(JavaVM **pvm, void **penv, void *args);
jint JNI_GetCreatedJavaVMs(JavaVM **, jsize, jsize *);

#ifdef __cplusplus
}
#endif

#endif  // SOURCE_RUNTIME_IOS_JNI_INVOKE_H
