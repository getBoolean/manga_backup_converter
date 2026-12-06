//! WebView2 (Windows). Uses the COM API directly for what wry lacks.
//!
//! Isolation: every session is an InPrivate WebView2 profile with its own
//! profile name, so cookies and web storage are neither shared between
//! sessions nor written to disk. The environment's user data folder is a
//! per-process directory under `--data-root`; the helper wipes stale ones at
//! start-up and its own at exit (KTD20).

use std::{cell::RefCell, path::Path, rc::Rc};

use tao::{event_loop::EventLoopProxy, window::Window};
use webview2_com::{
  take_pwstr, AddScriptToExecuteOnDocumentCreatedCompletedHandler, ClearBrowsingDataCompletedHandler,
  FrameCreatedEventHandler, FrameWebMessageReceivedEventHandler,
  Microsoft::Web::WebView2::Win32::*, NavigationCompletedEventHandler, NavigationStartingEventHandler,
  WebMessageReceivedEventHandler, WebResourceRequestedEventHandler, WebResourceResponseReceivedEventHandler,
};
use windows::{
  core::{Interface, BOOL, HSTRING, PWSTR},
  Win32::UI::Shell::SHCreateMemStream,
};
use wry::{WebContext, WebView, WebViewBuilder, WebViewBuilderExtWindows, WebViewExtWindows};

use super::Caps;
use crate::{policy, Shared, UserEvent};

pub const ENGINE: &str = "webview2";

/// Whether the message source URI identifies the posting frame: the
/// WebView's `WebMessageReceived` reports the top-level document's URL, and
/// the helper forwards child-frame messages with the frame's own URL.
pub const IPC_URI_IS_POSTING_FRAME: bool = true;

/// The engine's post function, captured at document start: WebView2's
/// `window.chrome.webview.postMessage`, received by `WebMessageReceived`
/// (and per-frame `WebMessageReceived` for child frames).
pub const POST_EXPR: &str =
  "(function(){var w=window.chrome&&window.chrome.webview;return w&&typeof w.postMessage==='function'?w.postMessage.bind(w):null})()";

pub static CAPS: Caps = Caps {
  status_codes: true,
  navigation_failures: true,
  storage: "ephemeral-per-session (InPrivate profile per session)",
  offline_enforced: true,
};

/// Asks the window to close the way the title bar's close button does: a
/// posted `WM_CLOSE` reaches the event loop as `CloseRequested` (test hook).
pub fn request_window_close(window: &Window) -> Result<(), String> {
  use tao::platform::windows::WindowExtWindows;
  use windows::Win32::{
    Foundation::{HWND, LPARAM, WPARAM},
    UI::WindowsAndMessaging::{PostMessageW, WM_CLOSE},
  };
  let hwnd = HWND(window.hwnd() as *mut core::ffi::c_void);
  unsafe { PostMessageW(Some(hwnd), WM_CLOSE, WPARAM(0), LPARAM(0)) }.map_err(|e| e.to_string())
}

pub fn display_missing() -> Option<String> {
  None
}

/// Puts the helper in a kill-on-close job object, so the WebView2 processes
/// it starts (which inherit the job) end with it, even when it is killed.
/// The handle is never closed; the system closes it when the helper exits.
/// Failure (for example a parent job that forbids nesting) only loses that
/// guarantee.
///
/// Measured on WebView2 157: after a kill, the browser process can still
/// stay in termination for 1-110 s (cause not identified), holding the data
/// directory; the client's wipe retry budget (`wipe` `retryMs`) covers that.
pub fn contain_child_processes() -> Result<(), String> {
  use windows::Win32::{
    Foundation::{SetHandleInformation, HANDLE_FLAGS, HANDLE_FLAG_INHERIT},
    System::{
      Console::{GetStdHandle, STD_ERROR_HANDLE, STD_INPUT_HANDLE, STD_OUTPUT_HANDLE},
      JobObjects::{
        AssignProcessToJobObject, CreateJobObjectW, JobObjectExtendedLimitInformation, SetInformationJobObject,
        JOBOBJECT_EXTENDED_LIMIT_INFORMATION, JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE,
      },
      Threading::GetCurrentProcess,
    },
  };
  unsafe {
    // The browser processes need no copy of the helper's stdio pipes: the
    // client's reads reach end-of-file when the helper itself exits.
    for std in [STD_INPUT_HANDLE, STD_OUTPUT_HANDLE, STD_ERROR_HANDLE] {
      if let Ok(h) = GetStdHandle(std) {
        if !h.is_invalid() {
          let _ = SetHandleInformation(h, HANDLE_FLAG_INHERIT.0, HANDLE_FLAGS(0));
        }
      }
    }
    let job = CreateJobObjectW(None, windows::core::PCWSTR::null()).map_err(|e| e.to_string())?;
    let mut info = JOBOBJECT_EXTENDED_LIMIT_INFORMATION::default();
    info.BasicLimitInformation.LimitFlags = JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE;
    SetInformationJobObject(
      job,
      JobObjectExtendedLimitInformation,
      (&info as *const JOBOBJECT_EXTENDED_LIMIT_INFORMATION).cast(),
      std::mem::size_of::<JOBOBJECT_EXTENDED_LIMIT_INFORMATION>() as u32,
    )
    .map_err(|e| e.to_string())?;
    AssignProcessToJobObject(job, GetCurrentProcess()).map_err(|e| e.to_string())
  }
}

pub fn web_context(dir: Option<&Path>) -> Option<WebContext> {
  Some(WebContext::new(dir.map(Path::to_path_buf)))
}

fn profile_name(sid: &str) -> String {
  let clean: String = sid.chars().filter(|c| c.is_ascii_alphanumeric() || *c == '-' || *c == '_').take(48).collect();
  format!("dwv-{clean}")
}

/// wry's default WebView2 arguments; passing our own replaces them.
const WRY_DEFAULT_ARGS: &str = "--disable-features=msWebOOUI,msPdfOOUI,msSmartScreenProtection";

pub fn configure_builder<'a>(
  b: WebViewBuilder<'a>,
  sid: &str,
  _proxy: EventLoopProxy<UserEvent>,
  offline: bool,
) -> WebViewBuilder<'a> {
  let b = b.with_profile_name(profile_name(sid));
  if offline {
    // Backstop for traffic WebResourceRequested never sees (WebSockets,
    // some service-worker fetches): no host other than loopback resolves,
    // and no proxy is used (L3): a system proxy on loopback is excluded from
    // the resolver rules and would otherwise resolve and fetch every host
    // itself. Every session of a helper uses the same arguments, as WebView2
    // requires for a shared data directory.
    b.with_additional_browser_args(offline_browser_args())
  } else {
    b
  }
}

/// WebView2 arguments of an offline helper.
pub fn offline_browser_args() -> String {
  format!("{WRY_DEFAULT_ARGS} --no-proxy-server --host-resolver-rules=\"MAP * ~NOTFOUND, EXCLUDE 127.0.0.1, EXCLUDE localhost\"")
}

pub fn build(b: WebViewBuilder<'_>, window: &Window) -> wry::Result<WebView> {
  b.build(window)
}

/// Keeps the session's native state alive (event tokens are dropped with
/// the WebView itself).
pub struct Native;

fn pwstr(f: impl FnOnce(*mut PWSTR) -> windows::core::Result<()>) -> String {
  let mut p = PWSTR::null();
  match f(&mut p) {
    Ok(()) => take_pwstr(p),
    Err(_) => String::new(),
  }
}

fn make_response(
  env: &ICoreWebView2Environment,
  status: i32,
  reason: &str,
  headers: &str,
  body: &[u8],
) -> windows::core::Result<ICoreWebView2WebResourceResponse> {
  unsafe {
    let stream = SHCreateMemStream(Some(body));
    env.CreateWebResourceResponse(stream.as_ref(), status, &HSTRING::from(reason), &HSTRING::from(headers))
  }
}

thread_local! {
  /// URLs answered with the offline block response: a main document among
  /// them is a failed navigation even though WebView2 sees an HTTP status.
  static OFFLINE_BLOCKED: RefCell<std::collections::HashSet<String>> = RefCell::new(std::collections::HashSet::new());
}

fn blocked(env: &ICoreWebView2Environment, url: &str) -> windows::core::Result<ICoreWebView2WebResourceResponse> {
  eprintln!("[helper] offline: blocked {url}");
  OFFLINE_BLOCKED.with(|b| b.borrow_mut().insert(url.to_string()));
  make_response(
    env,
    502,
    "Blocked by offline replay",
    "Content-Type: text/plain\r\nX-Desktop-Webview-Blocked: 1\r\n",
    b"blocked by desktop_webview offline replay",
  )
}

pub fn install(webview: &WebView, shared: Rc<RefCell<Shared>>, proxy: EventLoopProxy<UserEvent>) -> Result<Native, String> {
  let core = webview.webview();
  let env = webview.environment();
  let sid = shared.borrow().id.clone();
  let e = |e: windows::core::Error| e.to_string();
  let mut token = 0i64;
  unsafe {
    // Main-frame navigations: enforce the scheme policy on every hop.
    let (p, s, sh) = (proxy.clone(), sid.clone(), shared.clone());
    core
      .add_NavigationStarting(
        &NavigationStartingEventHandler::create(Box::new(move |_, args| {
          let Some(args) = args else { return Ok(()) };
          let uri = pwstr(|p| args.Uri(p));
          let mut nav_id = 0u64;
          let _ = args.NavigationId(&mut nav_id);
          let rejected = !policy::is_navigable(&uri);
          if rejected {
            args.SetCancel(true)?;
          }
          {
            let mut shared = sh.borrow_mut();
            let redirect = shared.nav_id == Some(nav_id);
            if !redirect {
              shared.awaiting_start = false;
              shared.nav_id = Some(nav_id);
            }
          }
          let _ = p.send_event(UserEvent::NavStarting { session: s.clone(), uri, rejected });
          Ok(())
        })),
        &mut token,
      )
      .map_err(e)?;

    let (p, s, sh) = (proxy.clone(), sid.clone(), shared.clone());
    core
      .add_NavigationCompleted(
        &NavigationCompletedEventHandler::create(Box::new(move |sender, args| {
          let Some(args) = args else { return Ok(()) };
          let mut nav_id = 0u64;
          let _ = args.NavigationId(&mut nav_id);
          // A completion for an older navigation (superseded or cancelled)
          // must not settle the current load.
          {
            let shared = sh.borrow();
            if shared.awaiting_start || shared.nav_id != Some(nav_id) {
              return Ok(());
            }
          }
          let mut ok = BOOL::default();
          let _ = args.IsSuccess(&mut ok);
          let mut status_code = 0i32;
          let status = args
            .cast::<ICoreWebView2NavigationCompletedEventArgs2>()
            .ok()
            .and_then(|a2| a2.HttpStatusCode(&mut status_code).ok())
            .map(|_| status_code as i64)
            .filter(|c| *c > 0);
          let mut err = COREWEBVIEW2_WEB_ERROR_STATUS::default();
          let _ = args.WebErrorStatus(&mut err);
          let url = sender.map(|w| pwstr(|p| w.Source(p))).unwrap_or_default();
          // Chromium refuses a redirect to `file:` (and other unsafe schemes)
          // before any response event, reporting only REDIRECT_FAILED; treat
          // it as the scheme-policy refusal (fail closed). Redirect loops
          // share this status.
          if !ok.as_bool() && err == COREWEBVIEW2_WEB_ERROR_STATUS_REDIRECT_FAILED {
            let _ = p.send_event(UserEvent::RedirectRejected {
              session: s.clone(),
              location: "a redirect target the engine refused (unsafe scheme or redirect loop)".into(),
            });
          }
          // WebView2 reports an HTTP error page (4xx/5xx) as IsSuccess=false
          // with WebErrorStatus UNKNOWN; the document still loaded, so a
          // received HTTP status counts as a completed load (same as WebKit).
          let was_blocked = OFFLINE_BLOCKED.with(|b| b.borrow_mut().remove(&url));
          let loaded = !was_blocked && (ok.as_bool() || status.is_some());
          let _ = p.send_event(UserEvent::NavFinished {
            session: s.clone(),
            url,
            ok: loaded,
            status,
            error: (!loaded).then(|| if was_blocked { "blocked by offline replay".to_string() } else { format!("WebView2 web error status {}", err.0) }),
          });
          Ok(())
        })),
        &mut token,
      )
      .map_err(e)?;

    // Every request: loadData substitution, observe/replace tiers, and
    // offline replay's deny-by-default.
    // All request source kinds where the runtime supports them, so
    // requests from cross-origin iframes and workers are seen as well.
    match core.cast::<ICoreWebView2_22>() {
      Ok(core22) => core22
        .AddWebResourceRequestedFilterWithRequestSourceKinds(
          &HSTRING::from("*"),
          COREWEBVIEW2_WEB_RESOURCE_CONTEXT_ALL,
          COREWEBVIEW2_WEB_RESOURCE_REQUEST_SOURCE_KINDS_ALL,
        )
        .map_err(e)?,
      Err(_) => core
        .AddWebResourceRequestedFilter(&HSTRING::from("*"), COREWEBVIEW2_WEB_RESOURCE_CONTEXT_ALL)
        .map_err(e)?,
    }

    // Page messages (the top-level document posts here).
    let (p, s) = (proxy.clone(), sid.clone());
    core
      .add_WebMessageReceived(
        &WebMessageReceivedEventHandler::create(Box::new(move |_, args| {
          let Some(args) = args else { return Ok(()) };
          let uri = pwstr(|u| args.Source(u));
          let body = pwstr(|b| args.TryGetWebMessageAsString(b));
          let _ = p.send_event(UserEvent::Ipc { session: s.clone(), uri, body });
          Ok(())
        })),
        &mut token,
      )
      .map_err(e)?;

    // Child frames post to per-frame message events, not the WebView's.
    // Forward them with the frame's document URL; the origin rule then
    // keeps only same-origin frames (nested frames are not subscribed).
    if let Ok(core4) = core.cast::<ICoreWebView2_4>() {
      let (p, s) = (proxy.clone(), sid.clone());
      core4
        .add_FrameCreated(
          &FrameCreatedEventHandler::create(Box::new(move |_, args| {
            let Some(args) = args else { return Ok(()) };
            let Ok(frame2) = args.Frame().and_then(|f| f.cast::<ICoreWebView2Frame2>()) else { return Ok(()) };
            let (p, s) = (p.clone(), s.clone());
            let mut frame_token = 0i64;
            frame2.add_WebMessageReceived(
              &FrameWebMessageReceivedEventHandler::create(Box::new(move |_, args| {
                let Some(args) = args else { return Ok(()) };
                let uri = pwstr(|u| args.Source(u));
                let body = pwstr(|b| args.TryGetWebMessageAsString(b));
                let _ = p.send_event(UserEvent::Ipc { session: s.clone(), uri, body });
                Ok(())
              })),
              &mut frame_token,
            )?;
            Ok(())
          })),
          &mut token,
        )
        .map_err(e)?;
    }
    let (sh, env2) = (shared.clone(), env.clone());
    core
      .add_WebResourceRequested(
        &WebResourceRequestedEventHandler::create(Box::new(move |_, args| {
          let Some(args) = args else { return Ok(()) };
          let req = args.Request()?;
          let url = pwstr(|p| req.Uri(p));
          let mut ctx = COREWEBVIEW2_WEB_RESOURCE_CONTEXT::default();
          let _ = args.ResourceContext(&mut ctx);

          let (substitute, offline) = {
            let mut shared = sh.borrow_mut();
            let substitute = match &shared.load_data {
              Some((base, _)) if ctx == COREWEBVIEW2_WEB_RESOURCE_CONTEXT_DOCUMENT && *base == url => shared.load_data.take().map(|(_, html)| html),
              _ => None,
            };
            (substitute, shared.offline)
          };
          if let Some(html) = substitute {
            args.SetResponse(&make_response(&env2, 200, "OK", "Content-Type: text/html; charset=utf-8\r\n", html.as_bytes())?)?;
            return Ok(());
          }
          if offline && !policy::is_loopback(&url) && url != "about:blank" {
            args.SetResponse(&blocked(&env2, &url)?)?;
          }
          Ok(())
        })),
        &mut token,
      )
      .map_err(e)?;

    // Redirect targets: Chromium refuses a 3xx to `file:` itself, so read the
    // Location header to report the policy failure by name.
    if let Ok(core2) = core.cast::<ICoreWebView2_2>() {
      let (p, s, sh) = (proxy.clone(), sid.clone(), shared.clone());
      core2
        .add_WebResourceResponseReceived(
          &WebResourceResponseReceivedEventHandler::create(Box::new(move |_, args| {
            let Some(args) = args else { return Ok(()) };
            let url = args.Request().map(|r| pwstr(|p| r.Uri(p))).unwrap_or_default();
            if !sh.borrow().load_chain.iter().any(|u| *u == url) {
              return Ok(());
            }
            let Ok(resp) = args.Response() else { return Ok(()) };
            let mut status = 0i32;
            let _ = resp.StatusCode(&mut status);
            if !(300..400).contains(&status) {
              return Ok(());
            }
            let location = resp.Headers().map(|h| pwstr(|p| h.GetHeader(&HSTRING::from("Location"), p))).unwrap_or_default();
            let absolute = location.split(['/', '?', '#']).next().is_some_and(|head| head.contains(':'));
            if absolute && !policy::is_navigable(&location) {
              let _ = p.send_event(UserEvent::RedirectRejected { session: s.clone(), location });
            }
            Ok(())
          })),
          &mut token,
        )
        .map_err(e)?;
    }
  }
  Ok(Native)
}

pub fn load_data(webview: &WebView, shared: &Rc<RefCell<Shared>>, html: &str, base: &str) -> Result<(), String> {
  // Navigate to the base URL and answer that main-document request with the
  // HTML, so the document's URL and origin are the base URL (Android's
  // `loadDataWithBaseURL`).
  shared.borrow_mut().load_data = Some((base.to_string(), html.to_string()));
  webview.load_url(base).map_err(|e| e.to_string())
}

pub fn stop(webview: &WebView) {
  unsafe {
    let _ = webview.webview().Stop();
  }
}

pub fn add_start_script(webview: &WebView, js: &str) -> Result<(), String> {
  let core = webview.webview();
  let js = HSTRING::from(js);
  AddScriptToExecuteOnDocumentCreatedCompletedHandler::wait_for_async_operation(
    Box::new(move |handler| unsafe { core.AddScriptToExecuteOnDocumentCreated(&js, &handler).map_err(webview2_com::Error::WindowsError) }),
    Box::new(|e, _| e),
  )
  .map_err(|e| format!("{e:?}"))
}

pub fn set_user_agent(webview: &WebView, ua: &str) -> Result<(), String> {
  unsafe {
    let settings = webview.webview().Settings().map_err(|e| e.to_string())?;
    let s2 = settings.cast::<ICoreWebView2Settings2>().map_err(|e| e.to_string())?;
    s2.SetUserAgent(&HSTRING::from(ua)).map_err(|e| e.to_string())
  }
}

/// Deletes the session's cookies and all browsing data, waiting for WebView2
/// to confirm. The InPrivate profile is discarded with the WebView as well.
pub fn clear_data(webview: &WebView) -> Result<(), String> {
  unsafe {
    let core = webview.webview();
    if let Ok(core2) = core.cast::<ICoreWebView2_2>() {
      core2.CookieManager().and_then(|m| m.DeleteAllCookies()).map_err(|e| format!("cookies: {e}"))?;
    }
    let profile = core
      .cast::<ICoreWebView2_13>()
      .and_then(|c| c.Profile())
      .and_then(|p| p.cast::<ICoreWebView2Profile2>())
      .map_err(|e| format!("profile: {e}"))?;
    ClearBrowsingDataCompletedHandler::wait_for_async_operation(
      Box::new(move |handler| profile.ClearBrowsingDataAll(&handler).map_err(webview2_com::Error::WindowsError)),
      Box::new(|e| e),
    )
    .map_err(|e| format!("browsing data: {e:?}"))
  }
}


#[cfg(test)]
mod tests {
  /// An offline helper uses no proxy (a loopback system proxy would resolve
  /// and fetch hosts the resolver rules refuse) and maps every host but
  /// loopback to NOTFOUND (L3).
  #[test]
  fn offline_arguments_refuse_proxies_and_hosts() {
    let args = super::offline_browser_args();
    assert!(args.contains("--no-proxy-server"), "{args}");
    assert!(args.contains("MAP * ~NOTFOUND"), "{args}");
    assert!(args.starts_with(super::WRY_DEFAULT_ARGS), "{args}");
  }
}
