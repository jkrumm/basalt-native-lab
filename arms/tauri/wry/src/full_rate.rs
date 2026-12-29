//! The `full-rate` build (`Basalt Lab Tauri Wry 120`): WebKit's page rendering updates at the display's own rate.
//!
//! WebKit holds `requestAnimationFrame`, style, layout and main-thread animations near 60 a second on a faster panel. WKWebView
//! has no public switch for it, so this turns the internal feature off through private API, which no lab app's channel
//! forbids: none goes to the Mac App Store. Every private selector is checked first and a missing one is logged.

use objc2::{
    ClassType, MainThreadMarker, msg_send,
    rc::Retained,
    runtime::{AnyObject, NSObjectProtocol},
    sel,
};
use objc2_foundation::{NSArray, NSString};
use objc2_web_kit::{WKPreferences, WKWebViewConfiguration};
use tauri::{
    DynRuntime, Manager, RunEvent, WebviewWindowBuilder,
    plugin::{Builder, TauriPlugin},
};
use tauri_runtime_wry::WebviewWindowBuilderWryExt;

const FEATURE: &str = "PreferPageRenderingUpdatesNear60FPSEnabled";

/// Creates the windows of the config that Tauri was told to leave alone, each with the feature off before its web view
/// exists. Runs on `Ready`, after the app's own setup.
pub fn plugin() -> TauriPlugin<DynRuntime> {
    Builder::new("full-rate")
        .on_event(|app, event| {
            if !matches!(event, RunEvent::Ready) {
                return;
            }
            for config in &app.config().app.windows {
                if app.get_webview_window(&config.label).is_some() {
                    continue;
                }
                let built = WebviewWindowBuilder::from_config(app, config).and_then(|builder| {
                    match configuration() {
                        Some(c) => builder.with_webview_configuration(c),
                        None => builder,
                    }
                    .build()
                });
                if let Err(e) = built {
                    eprintln!("lab: full-rate: window {}: {e}", config.label);
                    app.exit(1);
                }
            }
        })
        .build()
}

fn configuration() -> Option<Retained<WKWebViewConfiguration>> {
    let Some(mtm) = MainThreadMarker::new() else {
        eprintln!("lab: full-rate: not on the main thread, {FEATURE} stays on");
        return None;
    };
    // SAFETY: both are plain WebKit calls on the main thread, which `mtm` proves.
    let (config, preferences) = unsafe {
        let config = WKWebViewConfiguration::new(mtm);
        let preferences = config.preferences();
        (config, preferences)
    };
    turn_off(&preferences, FEATURE);
    Some(config)
}

fn turn_off(preferences: &WKPreferences, key: &str) {
    let class = WKPreferences::class();
    if !class.metaclass().responds_to(sel!(_features))
        || !preferences.respondsToSelector(sel!(_setEnabled:forFeature:))
    {
        eprintln!("lab: full-rate: WebKit has no feature API, {key} stays on");
        return;
    }
    // SAFETY: `+_features` was checked above and returns an array of `_WKFeature`.
    let features: Retained<NSArray<AnyObject>> = unsafe { msg_send![class, _features] };
    let feature = features.iter().find(|feature| {
        // SAFETY: only an object that answers `key` is sent it, and `_WKFeature.key` is a string.
        let responds: bool = unsafe { msg_send![&**feature, respondsToSelector: sel!(key)] };
        let name: Option<Retained<NSString>> =
            responds.then(|| unsafe { msg_send![&**feature, key] });
        name.is_some_and(|name| name.to_string() == key)
    });
    match feature {
        // SAFETY: the selector was checked above and takes a BOOL and a `_WKFeature`.
        Some(feature) => unsafe {
            let _: () = msg_send![preferences, _setEnabled: false, forFeature: &*feature];
        },
        None => eprintln!("lab: full-rate: WebKit has no feature {key}"),
    }
}
