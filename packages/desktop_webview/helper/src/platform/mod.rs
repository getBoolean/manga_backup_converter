//! Platform layer: what wry does not expose portably (`loadData` with a base
//! URL, runtime user agent, status codes, storage deletion) is implemented per
//! engine.

use serde_json::{json, Value};

#[cfg(target_os = "windows")]
mod windows;
#[cfg(target_os = "windows")]
pub use self::windows::*;

#[cfg(target_os = "macos")]
mod macos;
#[cfg(target_os = "macos")]
pub use self::macos::*;

#[cfg(target_os = "linux")]
mod linux;
#[cfg(target_os = "linux")]
pub use self::linux::*;

/// Navigation hooks for engines without native navigation IDs (WebKitGTK):
/// wry's navigation handler enforces the scheme policy on every navigation
/// it is asked about, and its page-load handler reports completions.
#[cfg(target_os = "linux")]
pub fn generic_navigation_hooks<'a>(
  b: wry::WebViewBuilder<'a>,
  sid: &str,
  proxy: tao::event_loop::EventLoopProxy<crate::UserEvent>,
) -> wry::WebViewBuilder<'a> {
  use crate::UserEvent;
  let (nav_proxy, nav_sid) = (proxy.clone(), sid.to_string());
  let (load_proxy, load_sid) = (proxy, sid.to_string());
  b.with_navigation_handler(move |uri| {
    let allowed = crate::policy::is_navigable(&uri);
    let _ = nav_proxy.send_event(UserEvent::NavStarting { session: nav_sid.clone(), uri: uri.clone(), rejected: !allowed });
    if !allowed {
      let _ = nav_proxy.send_event(UserEvent::NavFinished {
        session: nav_sid.clone(),
        url: uri,
        ok: false,
        status: None,
        error: Some("refused by scheme policy".into()),
      });
    }
    allowed
  })
  .with_on_page_load_handler(move |event, url| {
    if matches!(event, wry::PageLoadEvent::Finished) {
      let _ = load_proxy.send_event(UserEvent::NavFinished { session: load_sid.clone(), url, ok: true, status: None, error: None });
    }
  })
}

/// Whether pending evaluations end when a new document commits (WKWebView)
/// rather than when a navigation starts.
#[cfg(not(target_os = "macos"))]
pub const DRAIN_EVALS_ON_COMMIT: bool = false;

/// Channel names the engine reserves, with the reason (the WebKit engines
/// define their own; WebView2 reserves none).
#[cfg(target_os = "windows")]
pub const RESERVED_CHANNELS: &[(&str, &str)] = &[];

/// Cookies sent to [url], as the engine reports them.
#[cfg(not(target_os = "macos"))]
pub fn cookies_for_url(webview: &wry::WebView, url: &str) -> Result<Vec<wry::cookie::Cookie<'static>>, String> {
  webview.cookies_for_url(url).map_err(|e| e.to_string())
}

/// Engine capabilities reported in the `ready` event.
pub struct Caps {
  /// Whether completed loads report an HTTP status code.
  pub status_codes: bool,
  /// Whether failed navigations are detected.
  pub navigation_failures: bool,
  /// How session storage is isolated and removed.
  pub storage: &'static str,
  /// Whether `--offline` can block every non-loopback request.
  pub offline_enforced: bool,
}

impl Caps {
  pub fn to_json(&self) -> Value {
    json!({
      "statusCodes": self.status_codes,
      "navigationFailures": self.navigation_failures,
      "storage": self.storage,
      "offlineEnforced": self.offline_enforced,
      "loadDataBaseUrl": true,
      "messageChannels": "window.<name>.postMessage(string)",
      "syncScriptInterface": false,
    })
  }
}
