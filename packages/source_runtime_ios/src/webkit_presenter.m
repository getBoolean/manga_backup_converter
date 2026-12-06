// Minimal UIKit presentation helpers for WKWebViewBrowserPort (platform thread).
// Keeps UIKit out of FFIgen so webkit_bindings.g.dart stays small.

#import <UIKit/UIKit.h>
#import <WebKit/WebKit.h>

#include "source_runtime_ios.h"

static UIWindow *srt_foreground_window(void) {
  NSSet<UIScene *> *scenes = UIApplication.sharedApplication.connectedScenes;
  for (UIScene *scene in scenes) {
    if (![scene isKindOfClass:[UIWindowScene class]]) continue;
    UIWindowScene *ws = (UIWindowScene *)scene;
    if (ws.activationState != UISceneActivationStateForegroundActive) continue;
    if (ws.keyWindow != nil) return ws.keyWindow;
    if (ws.windows.count > 0) return ws.windows.firstObject;
  }
  return nil;
}

static UIViewController *srt_top_view_controller(void) {
  UIViewController *top = srt_foreground_window().rootViewController;
  while (top.presentedViewController != nil) {
    top = top.presentedViewController;
  }
  return top;
}

@interface SRTSheetPresenter : NSObject <UIAdaptivePresentationControllerDelegate>
@property(nonatomic, strong) UIViewController *controller;
@property(nonatomic, strong) WKWebView *webView;
@property(nonatomic, assign) srt_dismiss_callback onDismiss;
@property(nonatomic, assign) int64_t token;
@end

@implementation SRTSheetPresenter

- (void)presentationControllerDidDismiss:(UIPresentationController *)presentationController {
  (void)presentationController;
  srt_dismiss_callback cb = self.onDismiss;
  int64_t tok = self.token;
  self.onDismiss = NULL;
  if (cb != NULL) cb(tok);
}

@end

int32_t srt_webview_park(void *web_view) {
  if (web_view == NULL) return 0;
  UIWindow *window = srt_foreground_window();
  if (window == nil) return 0;
  WKWebView *wv = (__bridge WKWebView *)web_view;
  wv.autoresizingMask = UIViewAutoresizingNone;
  wv.frame = CGRectMake(-20000, -20000, 390, 844);
  [window addSubview:wv];
  return 1;
}

void srt_webview_detach(void *web_view) {
  if (web_view == NULL) return;
  WKWebView *wv = (__bridge WKWebView *)web_view;
  [wv removeFromSuperview];
}

void *srt_webview_present(void *web_view, srt_dismiss_callback on_dismiss, int64_t token) {
  if (web_view == NULL) return NULL;
  UIViewController *top = srt_top_view_controller();
  if (top == nil) return NULL;
  WKWebView *wv = (__bridge WKWebView *)web_view;
  UIViewController *controller = [[UIViewController alloc] init];
  // Subview rather than root view: UIKit refuses adopting an external WKWebView as root.
  UIView *root = controller.view;
  wv.frame = root.bounds;
  wv.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
  [root addSubview:wv];

  SRTSheetPresenter *presenter = [[SRTSheetPresenter alloc] init];
  presenter.controller = controller;
  presenter.webView = wv;
  presenter.onDismiss = on_dismiss;
  presenter.token = token;

  [top presentViewController:controller animated:YES completion:nil];
  controller.presentationController.delegate = presenter;
  return (__bridge_retained void *)presenter;
}

void srt_webview_dismiss(void *handle) {
  if (handle == NULL) return;
  SRTSheetPresenter *presenter = (__bridge_transfer SRTSheetPresenter *)handle;
  presenter.onDismiss = NULL;
  UIViewController *controller = presenter.controller;
  WKWebView *wv = presenter.webView;
  presenter.controller = nil;
  presenter.webView = nil;
  if (wv != nil && !srt_webview_park((__bridge void *)wv)) {
    [wv removeFromSuperview];
  }
  controller.presentationController.delegate = nil;
  if (controller.presentingViewController != nil && !controller.isBeingDismissed) {
    [controller dismissViewControllerAnimated:NO completion:nil];
  }
}
