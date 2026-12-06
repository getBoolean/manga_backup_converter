// Generates the FFIgen bindings for source_runtime_ios.
//
//   dart run tool/ffigen.dart        (from packages/source_runtime_ios)
//
// 1. lib/src/runtime_bindings.g.dart: the JNI invocation interface (jni.h:
//    JNI_CreateJavaVM, JNI_GetCreatedJavaVMs, JavaVM's invoke table) and the
//    native dispatcher's C API (src/source_runtime_ios.h).
// 2. lib/src/webkit_bindings.g.dart + src/webkit_bindings.g.m: the WebKit
//    classes and protocols the WKWebView probe drives, against the iOS SDK.
//
// jni.h/jni_md.h are the headers produced by the pinned runtime build
// (tools/tachi-source-runner/ios), committed under src/include/.
import 'dart:io';

import 'package:ffigen/ffigen.dart';
import 'package:logging/logging.dart';

const _assetId = 'package:source_runtime_ios/source_runtime_ios';
const _preamble = '''
// AUTO GENERATED FILE, DO NOT EDIT. Regenerate with `dart run tool/ffigen.dart`.
// ignore_for_file: type=lint, unused_import, unused_element
''';

// The WebKit/UIKit surface the WKWebView probe (U16) and U10's
// `WKWebViewBrowserPort` use.
const _webkitMembers = <String, Set<String>>{
  'WKWebView': {
    'alloc',
    'initWithFrame:configuration:',
    'loadRequest:',
    'loadData:MIMEType:characterEncodingName:baseURL:',
    'loadHTMLString:baseURL:',
    'customUserAgent',
    'setCustomUserAgent:',
    'navigationDelegate',
    'setNavigationDelegate:',
    'evaluateJavaScript:completionHandler:',
    'callAsyncJavaScript:arguments:inFrame:inContentWorld:completionHandler:',
    'stopLoading',
    'URL',
    'title',
    'isLoading',
    'configuration',
    'isInspectable',
    'setInspectable:',
  },
  'WKWebViewConfiguration': {
    'alloc',
    'new',
    'init',
    'userContentController',
    'setUserContentController:',
    'websiteDataStore',
    'setWebsiteDataStore:',
  },
  'WKUserContentController': {
    'alloc',
    'new',
    'init',
    'addUserScript:',
    'addScriptMessageHandler:name:',
    'removeScriptMessageHandlerForName:',
    'removeAllUserScripts',
    'addContentRuleList:',
    'removeAllContentRuleLists',
  },
  'WKUserScript': {'alloc', 'initWithSource:injectionTime:forMainFrameOnly:'},
  'WKWebsiteDataStore': {
    'nonPersistentDataStore',
    'httpCookieStore',
    'isPersistent',
    'allWebsiteDataTypes',
    'removeDataOfTypes:modifiedSince:completionHandler:',
    'fetchDataRecordsOfTypes:completionHandler:',
  },
  'WKWebsiteDataRecord': {'displayName', 'dataTypes'},
  'WKScriptMessage': {'body', 'name', 'frameInfo'},
  'WKHTTPCookieStore': {'getAllCookies:', 'setCookie:completionHandler:'},
  'WKFrameInfo': {'isMainFrame', 'securityOrigin', 'request'},
  'WKSecurityOrigin': {'protocol', 'host', 'port'},
  'WKContentWorld': {'pageWorld'},
  'WKContentRuleListStore': {
    'defaultStore',
    'compileContentRuleListForIdentifier:encodedContentRuleList:completionHandler:',
  },
  'WKContentRuleList': {'identifier'},
  'WKNavigation': <String>{},
  'WKNavigationAction': {'request', 'targetFrame', 'sourceFrame', 'navigationType'},
  'WKNavigationResponse': {'response', 'isForMainFrame'},
  'NSHTTPCookie': {
    'cookieWithProperties:',
    'name',
    'value',
    'domain',
    'path',
    'expiresDate',
    'isSecure',
    'isHTTPOnly',
  },
  'NSURLRequest': {'URL'},
  'NSMutableURLRequest': {'requestWithURL:'},
  'NSURLResponse': {'URL'},
  'NSURLCredential': <String>{},
  'NSURLAuthenticationChallenge': <String>{},
  'NSHTTPURLResponse': {'statusCode'},
};

// Foundation declares the HTTP members of NSURLRequest/NSMutableURLRequest in
// categories.
const _categoryMembers = <String, Set<String>>{
  'NSHTTPURLRequest': {'HTTPMethod', 'allHTTPHeaderFields', 'HTTPBody'},
  'NSMutableHTTPURLRequest': {'setValue:forHTTPHeaderField:'},
};

const _protocolMembers = <String, Set<String>>{
  'WKScriptMessageHandler': {'userContentController:didReceiveScriptMessage:'},
  'WKNavigationDelegate': {
    'webView:decidePolicyForNavigationAction:decisionHandler:',
    'webView:decidePolicyForNavigationResponse:decisionHandler:',
    'webView:didStartProvisionalNavigation:',
    'webView:didReceiveServerRedirectForProvisionalNavigation:',
    'webView:didCommitNavigation:',
    'webView:didFinishNavigation:',
    'webView:didFailNavigation:withError:',
    'webView:didFailProvisionalNavigation:withError:',
    'webViewWebContentProcessDidTerminate:',
  },
};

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
      entryPoints: [root.resolve('src/include/jni.h'), root.resolve('src/source_runtime_ios.h')],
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
      'JNI_CreateJavaVM',
      'JNI_GetCreatedJavaVMs',
      'JNI_GetDefaultJavaVMInitArgs',
      'srt_runtime_linked',
      'srt_runtime_state',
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
      'srt_webview_park',
      'srt_webview_detach',
      'srt_webview_present',
      'srt_webview_dismiss',
    }),
    structs: Structs.includeSet({'JavaVMInitArgs', 'JavaVMOption', 'JNIInvokeInterface_', 'JavaVM_'}),
    typedefs: Typedefs.includeSet({'JavaVM', 'srt_event_callback', 'srt_stream_callback', 'srt_dismiss_callback'}),
    macros: Macros.includeSet({
      'JNI_OK',
      'JNI_EDETACHED',
      'JNI_VERSION_21',
      'SRT_STATUS_OK',
      'SRT_STATUS_JAVA_EXCEPTION',
      'SRT_STATUS_DEADLINE',
      'SRT_STATUS_RUNTIME_ERROR',
      'SRT_OK',
      'SRT_ERR_NOT_LINKED',
      'SRT_ERR_STATE',
      'SRT_ERR_THREAD',
      'SRT_ERR_ARGUMENT',
      'SRT_STREAM_STDOUT',
      'SRT_STREAM_STDERR',
      'SRT_STREAM_EXIT',
    }),
    output: Output(
      dartFile: root.resolve('lib/src/runtime_bindings.g.dart'),
      preamble: _preamble,
      style: const NativeExternalBindings(assetId: _assetId),
    ),
  ).generate(logger: Logger.root);

  FfiGenerator(
    headers: Headers(
      entryPoints: [root.resolve('src/webkit_probe.h')],
      compilerOptions: [
        '-resource-dir',
        resourceDir,
        '-isysroot',
        iosSdkPath,
        '-target',
        iosTarget,
        '-x',
        'objective-c',
      ],
    ),
    objectiveC: ObjectiveC(
      interfaces: Interfaces(
        include: (d) => _webkitMembers.containsKey(d.originalName),
        includeMember: (d, member) => _webkitMembers[d.originalName]?.contains(member) ?? false,
      ),
      protocols: Protocols(
        include: (d) => _protocolMembers.containsKey(d.originalName),
        includeMember: (d, member) => _protocolMembers[d.originalName]?.contains(member) ?? false,
      ),
      // Only the named categories: transitive inclusion would also generate
      // every category on included interfaces (UIView's, through WKWebView's
      // superclass).
      categories: Categories(
        include: (d) => _categoryMembers.containsKey(d.originalName),
        includeMember: (d, member) => _categoryMembers[d.originalName]?.contains(member) ?? false,
        includeTransitive: false,
      ),
    ),
    enums: Enums.includeSet({
      'WKUserScriptInjectionTime',
      'WKNavigationActionPolicy',
      'WKNavigationResponsePolicy',
      'WKNavigationType',
    }),
    output: Output(
      dartFile: root.resolve('lib/src/webkit_bindings.g.dart'),
      objectiveCFile: root.resolve('src/webkit_bindings.g.m'),
      preamble: _preamble,
      style: const NativeExternalBindings(assetId: _assetId),
    ),
  ).generate(logger: Logger.root);
}
