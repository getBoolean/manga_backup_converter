library;

/// No-op Linux platform registrant for `flutter_inappwebview`.
///
/// Desktop platforms use `packages/desktop_webview` (WebKitGTK/WKWebView/WebView2)
/// instead of `flutter_inappwebview_linux` (which requires WPE WebKit).
class LinuxInAppWebViewPlatform {
  static void registerWith() {}
}
