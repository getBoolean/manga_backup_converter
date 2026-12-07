// Generates the FFIgen bindings for source_runtime_ios.
//
//   dart run tool/ffigen.dart        (from packages/source_runtime_ios)
//
// Generates lib/src/runtime_bindings.g.dart: the JNI invocation interface
// (src/include/jni_invoke.h: JNI_GetCreatedJavaVMs, JavaVM's invoke table) and
// the native dispatcher + WKWebView C bridge API (src/source_runtime_ios.h).
import 'dart:io';

import 'package:ffigen/ffigen.dart';
import 'package:logging/logging.dart';

const _assetId = 'package:source_runtime_ios/source_runtime_ios';
const _preamble = '''
// AUTO GENERATED FILE, DO NOT EDIT. Regenerate with `dart run tool/ffigen.dart`.
// ignore_for_file: type=lint, unused_import, unused_element
''';

void main() {
  Logger.root
    ..level = Level.WARNING
    ..onRecord.listen((r) => stderr.writeln('${r.level.name}: ${r.message}'));
  final Uri root = Platform.script.resolve('../');
  const iosTarget = 'arm64-apple-ios15.0';
  // The libclang ffigen loads does not always find its own builtin headers
  // (stdarg.h) on its own; point it at Xcode's clang resource directory.
  final String resourceDir =
      (Process.runSync('xcrun', ['--sdk', 'iphoneos', 'clang', '-print-resource-dir']).stdout as String).trim();

  FfiGenerator(
    headers: Headers(
      entryPoints: [root.resolve('src/include/jni_invoke.h'), root.resolve('src/source_runtime_ios.h')],
      compilerOptions: [
        '-resource-dir',
        resourceDir,
        '-isysroot',
        iosSdkPath,
        '-target',
        iosTarget,
        '-I${root.resolve('src/include/').toFilePath()}',
      ],
    ),
    functions: Functions.includeSet({
      'JNI_GetCreatedJavaVMs',
      'srt_runtime_linked',
      'srt_runtime_start',
      'srt_set_backedge_poll',
      'srt_global_ref_count',
      'srt_free',
      'srt_worker_set_callback',
      'srt_worker_start',
      'srt_worker_write',
      'srt_worker_close_input',
      'srt_worker_kill',
      'srt_worker_count',
      'srt_armed_deadlines',
      'srt_fired_deadlines',
      'srt_loaded_image_count',
      'srt_wk_set_callbacks',
      'srt_wk_compile_rules',
      'srt_wk_release_rules',
      'srt_wk_create',
      'srt_wk_load_url',
      'srt_wk_load_data',
      'srt_wk_stop',
      'srt_wk_evaluate',
      'srt_wk_set_user_script',
      'srt_wk_get_cookies',
      'srt_wk_set_cookie',
      'srt_wk_set_user_agent',
      'srt_wk_present',
      'srt_wk_dismiss',
      'srt_wk_close',
    }),
    structs: Structs.includeSet({'JNIInvokeInterface_', 'JavaVM_'}),
    typedefs: Typedefs.includeSet({'JavaVM', 'srt_event_callback', 'srt_stream_callback'}),
    macros: Macros.includeSet({
      'JNI_OK',
      'JNI_EDETACHED',
      'JNI_VERSION_21',
      'SRT_OK',
      'SRT_ERR_NOT_LINKED',
      'SRT_STREAM_STDOUT',
      'SRT_STREAM_STDERR',
      'SRT_STREAM_EXIT',
      'SRT_WK_EVENT_COMMIT',
      'SRT_WK_EVENT_FINISH',
      'SRT_WK_EVENT_FAIL',
      'SRT_WK_EVENT_SCHEME_REFUSED',
      'SRT_WK_EVENT_TERMINATED',
      'SRT_WK_EVENT_MESSAGE',
      'SRT_WK_EVENT_DISMISSED',
    }),
    output: Output(
      dartFile: root.resolve('lib/src/runtime_bindings.g.dart'),
      preamble: _preamble,
      style: const NativeExternalBindings(assetId: _assetId),
    ),
  ).generate(logger: Logger.root);
}
