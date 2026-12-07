// Objective-C WebKit/UIKit bridge for WKWebViewBrowserPort (platform thread).
// Keeps WKNavigationDelegate, WKScriptMessageHandler, completion blocks, and
// UIKit sheet presentation in Objective-C so ffigen only binds the thin C API.

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <WebKit/WebKit.h>

#include <math.h>
#include <stdlib.h>
#include <string.h>

#include "source_runtime_ios.h"

static srt_event_callback g_on_event = NULL;
static srt_event_callback g_on_op = NULL;

static NSMutableDictionary<NSNumber *, id> *srt_sessions(void) {
  static NSMutableDictionary<NSNumber *, id> *map = nil;
  if (map == nil) map = [NSMutableDictionary dictionary];
  return map;
}

static NSMutableDictionary<NSNumber *, WKContentRuleList *> *srt_rules(void) {
  static NSMutableDictionary<NSNumber *, WKContentRuleList *> *map = nil;
  if (map == nil) map = [NSMutableDictionary dictionary];
  return map;
}

static char *srt_str_copy(NSString *str) {
  if (str == nil) return NULL;
  const char *utf8 = str.UTF8String;
  return utf8 != NULL ? strdup(utf8) : NULL;
}

static char *srt_json_copy(id obj) {
  if (obj == nil) return NULL;
  NSError *err = nil;
  NSData *data = [NSJSONSerialization dataWithJSONObject:obj options:0 error:&err];
  if (data == nil) return NULL;
  char *buf = (char *)malloc(data.length + 1);
  if (buf == NULL) return NULL;
  memcpy(buf, data.bytes, data.length);
  buf[data.length] = '\0';
  return buf;
}

static id srt_json_parse(const char *json) {
  if (json == NULL || json[0] == '\0') return nil;
  NSData *data = [NSData dataWithBytes:json length:strlen(json)];
  return [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
}

static void srt_emit_event(int64_t session_id, int32_t kind, char *payload) {
  srt_event_callback cb = g_on_event;
  if (cb != NULL) {
    cb(session_id, kind, payload);
  } else {
    free(payload);
  }
}

static void srt_emit_op(int64_t op_id, int32_t status, char *payload) {
  srt_event_callback cb = g_on_op;
  if (cb != NULL) {
    cb(op_id, status, payload);
  } else {
    free(payload);
  }
}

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

static BOOL srt_park_webview(WKWebView *wv) {
  UIWindow *window = srt_foreground_window();
  if (window == nil) return NO;
  wv.autoresizingMask = UIViewAutoresizingNone;
  wv.frame = CGRectMake(-20000, -20000, 390, 844);
  [window addSubview:wv];
  return YES;
}

static BOOL srt_allowed_url(NSURL *url, BOOL mainFrame) {
  if (url == nil) return NO;
  NSString *scheme = url.scheme.lowercaseString;
  if (([scheme isEqualToString:@"http"] || [scheme isEqualToString:@"https"]) &&
      url.host.length > 0) {
    return YES;
  }
  if ([scheme isEqualToString:@"about"]) {
    NSURLComponents *c = [NSURLComponents componentsWithURL:url resolvingAgainstBaseURL:NO];
    if (c.query == nil && [c.path isEqualToString:@"blank"]) return YES;
    if (!mainFrame && c.query == nil && [c.path isEqualToString:@"srcdoc"]) return YES;
  }
  return NO;
}

@interface SRTWebViewSession
    : NSObject <WKNavigationDelegate, WKScriptMessageHandler, UIAdaptivePresentationControllerDelegate>
@property(nonatomic, assign) int64_t sessionId;
@property(nonatomic, copy) NSString *bridgeName;
@property(nonatomic, strong) WKUserContentController *controller;
@property(nonatomic, strong) WKWebsiteDataStore *store;
@property(nonatomic, strong) WKWebView *webView;
@property(nonatomic, strong) UIViewController *presentedController;
@property(nonatomic, assign) NSInteger lastStatusCode;
@property(nonatomic, assign) BOOL closed;
- (void)dismissSheet;
@end

@implementation SRTWebViewSession

- (void)dismissSheet {
  UIViewController *controller = self.presentedController;
  self.presentedController = nil;
  if (controller == nil) return;
  controller.presentationController.delegate = nil;
  WKWebView *wv = self.webView;
  if (wv != nil) {
    if (self.closed || !srt_park_webview(wv)) {
      [wv removeFromSuperview];
    }
  }
  if (controller.presentingViewController != nil && !controller.isBeingDismissed) {
    [controller dismissViewControllerAnimated:NO completion:nil];
  }
}

- (void)presentationControllerDidDismiss:(UIPresentationController *)presentationController {
  (void)presentationController;
  UIViewController *controller = self.presentedController;
  self.presentedController = nil;
  controller.presentationController.delegate = nil;
  WKWebView *wv = self.webView;
  if (wv != nil && !self.closed && !srt_park_webview(wv)) {
    [wv removeFromSuperview];
  }
  if (!self.closed) {
    srt_emit_event(self.sessionId, SRT_WK_EVENT_DISMISSED, NULL);
  }
}

- (void)webView:(WKWebView *)webView
    decidePolicyForNavigationAction:(WKNavigationAction *)navigationAction
                    decisionHandler:(void (^)(WKNavigationActionPolicy))decisionHandler {
  (void)webView;
  if (self.closed || self.webView == nil) {
    decisionHandler(WKNavigationActionPolicyCancel);
    return;
  }
  NSURL *url = navigationAction.request.URL;
  BOOL mainFrame = navigationAction.targetFrame == nil || navigationAction.targetFrame.isMainFrame;
  if (!srt_allowed_url(url, mainFrame)) {
    srt_emit_event(self.sessionId,
                   SRT_WK_EVENT_SCHEME_REFUSED,
                   srt_json_copy(@{
                     @"main": @(mainFrame),
                     @"scheme": url.scheme ?: @"",
                   }));
    decisionHandler(WKNavigationActionPolicyCancel);
    return;
  }
  decisionHandler(WKNavigationActionPolicyAllow);
}

- (void)webView:(WKWebView *)webView
    decidePolicyForNavigationResponse:(WKNavigationResponse *)navigationResponse
                      decisionHandler:(void (^)(WKNavigationResponsePolicy))decisionHandler {
  (void)webView;
  if (!self.closed && navigationResponse.isForMainFrame &&
      [navigationResponse.response isKindOfClass:[NSHTTPURLResponse class]]) {
    self.lastStatusCode = ((NSHTTPURLResponse *)navigationResponse.response).statusCode;
  }
  decisionHandler(WKNavigationResponsePolicyAllow);
}

- (void)webView:(WKWebView *)webView didCommitNavigation:(WKNavigation *)navigation {
  (void)navigation;
  if (self.closed) return;
  NSMutableDictionary *d = [NSMutableDictionary dictionary];
  if (webView.URL.absoluteString != nil) d[@"url"] = webView.URL.absoluteString;
  srt_emit_event(self.sessionId, SRT_WK_EVENT_COMMIT, srt_json_copy(d));
}

- (void)webView:(WKWebView *)webView didFinishNavigation:(WKNavigation *)navigation {
  if (self.closed) return;
  NSMutableDictionary *d = [NSMutableDictionary dictionary];
  d[@"nav"] = @((int64_t)(uintptr_t)navigation);
  if (webView.URL.absoluteString != nil) d[@"url"] = webView.URL.absoluteString;
  if (self.lastStatusCode >= 0) d[@"status"] = @(self.lastStatusCode);
  srt_emit_event(self.sessionId, SRT_WK_EVENT_FINISH, srt_json_copy(d));
}

- (void)emitFail:(WKNavigation *)navigation error:(NSError *)error {
  if (self.closed) return;
  NSMutableDictionary *d = [NSMutableDictionary dictionary];
  d[@"nav"] = @((int64_t)(uintptr_t)navigation);
  NSString *failing = error.userInfo[NSURLErrorFailingURLStringErrorKey];
  if ([failing isKindOfClass:[NSString class]]) d[@"url"] = failing;
  if (error.domain != nil) d[@"domain"] = error.domain;
  d[@"code"] = @(error.code);
  if (error.localizedDescription != nil) d[@"message"] = error.localizedDescription;
  srt_emit_event(self.sessionId, SRT_WK_EVENT_FAIL, srt_json_copy(d));
}

- (void)webView:(WKWebView *)webView
    didFailNavigation:(WKNavigation *)navigation
            withError:(NSError *)error {
  (void)webView;
  [self emitFail:navigation error:error];
}

- (void)webView:(WKWebView *)webView
    didFailProvisionalNavigation:(WKNavigation *)navigation
                       withError:(NSError *)error {
  (void)webView;
  [self emitFail:navigation error:error];
}

- (void)webViewWebContentProcessDidTerminate:(WKWebView *)webView {
  (void)webView;
  if (self.closed) return;
  srt_emit_event(self.sessionId, SRT_WK_EVENT_TERMINATED, NULL);
}

- (void)userContentController:(WKUserContentController *)userContentController
      didReceiveScriptMessage:(WKScriptMessage *)message {
  (void)userContentController;
  if (self.closed) return;
  if (![message.body isKindOfClass:[NSDictionary class]]) return;
  NSDictionary *body = (NSDictionary *)message.body;
  NSString *channel = body[@"c"];
  NSString *text = body[@"m"];
  if (![channel isKindOfClass:[NSString class]] || ![text isKindOfClass:[NSString class]]) return;
  WKSecurityOrigin *origin = message.frameInfo.securityOrigin;
  srt_emit_event(self.sessionId,
                 SRT_WK_EVENT_MESSAGE,
                 srt_json_copy(@{
                   @"c": channel,
                   @"m": text,
                   @"scheme": origin.protocol ?: @"",
                   @"host": origin.host ?: @"",
                   @"port": @(origin.port),
                 }));
}

@end

// ---------------------------------------------------------------------------
// C API

void srt_wk_set_callbacks(srt_event_callback on_event, srt_event_callback on_op) {
  g_on_event = on_event;
  g_on_op = on_op;
}

void srt_wk_compile_rules(int64_t op_id, const char *identifier, const char *rules_json) {
  NSString *ident = identifier != NULL ? [NSString stringWithUTF8String:identifier] : @"srt-offline";
  NSString *rules = rules_json != NULL ? [NSString stringWithUTF8String:rules_json] : @"[]";
  [WKContentRuleListStore.defaultStore
      compileContentRuleListForIdentifier:ident
                   encodedContentRuleList:rules
                        completionHandler:^(WKContentRuleList *list, NSError *error) {
                          if (list == nil) {
                            srt_emit_op(op_id, 0, srt_str_copy(error.localizedDescription ?: @"?"));
                            return;
                          }
                          srt_rules()[@(op_id)] = list;
                          srt_emit_op(op_id, 1, NULL);
                        }];
}

void srt_wk_release_rules(int64_t rule_id) {
  [srt_rules() removeObjectForKey:@(rule_id)];
}

int32_t srt_wk_create(int64_t session_id,
                      const char *user_agent,
                      int32_t inspectable,
                      int64_t rule_id,
                      const char *bridge_name) {
  WKUserContentController *controller = [[WKUserContentController alloc] init];
  if (rule_id > 0) {
    WKContentRuleList *list = srt_rules()[@(rule_id)];
    if (list != nil) [controller addContentRuleList:list];
  }
  WKWebsiteDataStore *store = [WKWebsiteDataStore nonPersistentDataStore];
  WKWebViewConfiguration *config = [[WKWebViewConfiguration alloc] init];
  config.userContentController = controller;
  config.websiteDataStore = store;

  WKWebView *wv = [[WKWebView alloc] initWithFrame:CGRectMake(0, 0, 390, 844) configuration:config];
  if (inspectable) {
    if (@available(iOS 16.4, *)) {
      wv.inspectable = YES;
    }
  }
  if (user_agent != NULL) {
    wv.customUserAgent = [NSString stringWithUTF8String:user_agent];
  }

  NSString *bridge = bridge_name != NULL ? [NSString stringWithUTF8String:bridge_name] : @"srt";
  SRTWebViewSession *s = [[SRTWebViewSession alloc] init];
  s.sessionId = session_id;
  s.bridgeName = bridge;
  s.controller = controller;
  s.store = store;
  s.webView = wv;
  s.lastStatusCode = -1;

  [controller addScriptMessageHandler:s name:bridge];
  wv.navigationDelegate = s;
  srt_sessions()[@(session_id)] = s;
  return srt_park_webview(wv) ? 1 : 0;
}

int64_t srt_wk_load_url(int64_t session_id, const char *url, const char *headers_json) {
  SRTWebViewSession *s = srt_sessions()[@(session_id)];
  if (s == nil || s.closed || s.webView == nil || url == NULL) return 0;
  NSURL *nsUrl = [NSURL URLWithString:[NSString stringWithUTF8String:url]];
  if (nsUrl == nil) return -1;
  s.lastStatusCode = -1;
  NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:nsUrl];
  id headers = srt_json_parse(headers_json);
  if ([headers isKindOfClass:[NSDictionary class]]) {
    for (id key in (NSDictionary *)headers) {
      id val = ((NSDictionary *)headers)[key];
      if ([key isKindOfClass:[NSString class]] && [val isKindOfClass:[NSString class]]) {
        [req setValue:(NSString *)val forHTTPHeaderField:(NSString *)key];
      }
    }
  }
  WKNavigation *nav = [s.webView loadRequest:req];
  return (int64_t)(uintptr_t)nav;
}

int64_t srt_wk_load_data(int64_t session_id, const char *html, const char *base_url) {
  SRTWebViewSession *s = srt_sessions()[@(session_id)];
  if (s == nil || s.closed || s.webView == nil || html == NULL || base_url == NULL) return 0;
  NSURL *nsBase = [NSURL URLWithString:[NSString stringWithUTF8String:base_url]];
  if (nsBase == nil) return -1;
  s.lastStatusCode = -1;
  NSData *data = [NSData dataWithBytes:html length:strlen(html)];
  WKNavigation *nav = [s.webView loadData:data
                                 MIMEType:@"text/html"
                    characterEncodingName:@"utf-8"
                                  baseURL:nsBase];
  return (int64_t)(uintptr_t)nav;
}

void srt_wk_stop(int64_t session_id) {
  SRTWebViewSession *s = srt_sessions()[@(session_id)];
  if (s != nil && !s.closed) [s.webView stopLoading];
}

void srt_wk_evaluate(int64_t session_id, int64_t op_id, const char *body, const char *script_arg) {
  SRTWebViewSession *s = srt_sessions()[@(session_id)];
  if (s == nil || s.closed || s.webView == nil || body == NULL) {
    srt_emit_op(op_id, 3, strdup("Session closed"));
    return;
  }
  NSString *bodyStr = [NSString stringWithUTF8String:body] ?: @"";
  if (script_arg == NULL) {
    [s.webView evaluateJavaScript:bodyStr
                completionHandler:^(id result, NSError *error) {
                  (void)result;
                  (void)error;
                  srt_emit_op(op_id, 1, NULL);
                }];
    return;
  }
  NSString *argStr = [NSString stringWithUTF8String:script_arg] ?: @"";
  [s.webView callAsyncJavaScript:bodyStr
                       arguments:@{@"s": argStr}
                         inFrame:nil
                  inContentWorld:WKContentWorld.pageWorld
               completionHandler:^(id result, NSError *error) {
                 if ([result isKindOfClass:[NSString class]]) {
                   srt_emit_op(op_id, 1, srt_str_copy((NSString *)result));
                   return;
                 }
                 if (error != nil) {
                   if ([error.domain isEqualToString:@"WKErrorDomain"] && error.code == 4) {
                     NSString *msg = error.userInfo[@"WKJavaScriptExceptionMessage"];
                     if (![msg isKindOfClass:[NSString class]]) msg = error.localizedDescription;
                     srt_emit_op(op_id, 2, srt_str_copy(msg ?: @"Script error"));
                   } else {
                     NSString *msg = [NSString stringWithFormat:@"%@ (%ld)",
                                      error.localizedDescription ?: @"error", (long)error.code];
                     srt_emit_op(op_id, 3, srt_str_copy(msg));
                   }
                   return;
                 }
                 srt_emit_op(op_id, 0, NULL);
               }];
}

void srt_wk_set_user_script(int64_t session_id, const char *source) {
  SRTWebViewSession *s = srt_sessions()[@(session_id)];
  if (s == nil || s.closed) return;
  [s.controller removeAllUserScripts];
  if (source == NULL || source[0] == '\0') return;
  NSString *src = [NSString stringWithUTF8String:source];
  if (src == nil) return;
  WKUserScript *script = [[WKUserScript alloc] initWithSource:src
                                                injectionTime:WKUserScriptInjectionTimeAtDocumentStart
                                             forMainFrameOnly:NO];
  [s.controller addUserScript:script];
}

void srt_wk_get_cookies(int64_t session_id, int64_t op_id) {
  SRTWebViewSession *s = srt_sessions()[@(session_id)];
  if (s == nil || s.closed) {
    srt_emit_op(op_id, 0, NULL);
    return;
  }
  [s.store.httpCookieStore getAllCookies:^(NSArray<NSHTTPCookie *> *cookies) {
    NSMutableArray *arr = [NSMutableArray arrayWithCapacity:cookies.count];
    for (NSHTTPCookie *c in cookies) {
      NSMutableDictionary *d = [NSMutableDictionary dictionaryWithDictionary:@{
        @"name": c.name ?: @"",
        @"value": c.value ?: @"",
        @"domain": c.domain ?: @"",
        @"path": c.path ?: @"/",
        @"secure": @(c.isSecure),
        @"httpOnly": @(c.isHTTPOnly),
      }];
      if (c.expiresDate != nil) {
        d[@"expiresMs"] = @((int64_t)llround(c.expiresDate.timeIntervalSince1970 * 1000.0));
      }
      [arr addObject:d];
    }
    srt_emit_op(op_id, 1, srt_json_copy(arr));
  }];
}

void srt_wk_set_cookie(int64_t session_id, int64_t op_id, const char *cookie_json) {
  SRTWebViewSession *s = srt_sessions()[@(session_id)];
  if (s == nil || s.closed) {
    srt_emit_op(op_id, 0, NULL);
    return;
  }
  id parsed = srt_json_parse(cookie_json);
  if (![parsed isKindOfClass:[NSDictionary class]]) {
    srt_emit_op(op_id, 0, NULL);
    return;
  }
  NSDictionary *dict = (NSDictionary *)parsed;
  NSMutableDictionary *props = [NSMutableDictionary dictionary];
  if ([dict[@"name"] isKindOfClass:[NSString class]]) props[NSHTTPCookieName] = dict[@"name"];
  if ([dict[@"value"] isKindOfClass:[NSString class]]) props[NSHTTPCookieValue] = dict[@"value"];
  if ([dict[@"domain"] isKindOfClass:[NSString class]]) props[NSHTTPCookieDomain] = dict[@"domain"];
  if ([dict[@"path"] isKindOfClass:[NSString class]]) props[NSHTTPCookiePath] = dict[@"path"];
  if ([dict[@"secure"] boolValue]) props[NSHTTPCookieSecure] = @"TRUE";
  if ([dict[@"httpOnly"] boolValue]) props[@"HttpOnly"] = @"TRUE";
  if ([dict[@"expiresMs"] isKindOfClass:[NSNumber class]]) {
    props[NSHTTPCookieExpires] =
        [NSDate dateWithTimeIntervalSince1970:[dict[@"expiresMs"] doubleValue] / 1000.0];
  }
  NSHTTPCookie *cookie = [NSHTTPCookie cookieWithProperties:props];
  if (cookie == nil) {
    srt_emit_op(op_id, 0, NULL);
    return;
  }
  [s.store.httpCookieStore setCookie:cookie
                   completionHandler:^{
                     srt_emit_op(op_id, 1, NULL);
                   }];
}

void srt_wk_set_user_agent(int64_t session_id, const char *user_agent) {
  SRTWebViewSession *s = srt_sessions()[@(session_id)];
  if (s == nil || s.closed || user_agent == NULL) return;
  s.webView.customUserAgent = [NSString stringWithUTF8String:user_agent];
}

int32_t srt_wk_present(int64_t session_id) {
  SRTWebViewSession *s = srt_sessions()[@(session_id)];
  if (s == nil || s.closed || s.webView == nil) return 0;
  UIViewController *top = srt_top_view_controller();
  if (top == nil) return 0;
  UIViewController *controller = [[UIViewController alloc] init];
  UIView *root = controller.view;
  s.webView.frame = root.bounds;
  s.webView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
  [root addSubview:s.webView];
  s.presentedController = controller;
  [top presentViewController:controller animated:YES completion:nil];
  controller.presentationController.delegate = s;
  return 1;
}

void srt_wk_dismiss(int64_t session_id) {
  SRTWebViewSession *s = srt_sessions()[@(session_id)];
  if (s != nil) [s dismissSheet];
}

void srt_wk_close(int64_t session_id, int64_t op_id, int32_t delete_storage) {
  NSMutableDictionary *sessions = srt_sessions();
  SRTWebViewSession *s = sessions[@(session_id)];
  if (s == nil) {
    if (op_id > 0) {
      srt_emit_op(op_id, 1, srt_json_copy(@{@"records": @0, @"cookies": @0}));
    }
    return;
  }
  s.closed = YES;
  [sessions removeObjectForKey:@(session_id)];
  [s dismissSheet];
  WKWebView *wv = s.webView;
  if (wv != nil) {
    [wv stopLoading];
    wv.navigationDelegate = nil;
    [wv removeFromSuperview];
  }
  [s.controller removeScriptMessageHandlerForName:s.bridgeName];
  [s.controller removeAllUserScripts];
  WKWebsiteDataStore *store = s.store;
  s.webView = nil;
  if (!delete_storage) {
    if (op_id > 0) srt_emit_op(op_id, 1, NULL);
    return;
  }
  NSSet<NSString *> *types = WKWebsiteDataStore.allWebsiteDataTypes;
  [store removeDataOfTypes:types
             modifiedSince:[NSDate dateWithTimeIntervalSince1970:0]
         completionHandler:^{
           __block NSInteger leftRecords = -1;
           __block NSInteger leftCookies = -1;
           void (^checkDone)(void) = ^{
             if (leftRecords >= 0 && leftCookies >= 0) {
               srt_emit_op(op_id, 1, srt_json_copy(@{
                 @"records": @(leftRecords),
                 @"cookies": @(leftCookies),
               }));
             }
           };
           [store fetchDataRecordsOfTypes:types
                        completionHandler:^(NSArray<WKWebsiteDataRecord *> *records) {
                          leftRecords = (NSInteger)records.count;
                          checkDone();
                        }];
           [store.httpCookieStore getAllCookies:^(NSArray<NSHTTPCookie *> *cookies) {
             leftCookies = (NSInteger)cookies.count;
             checkDone();
           }];
         }];
}
