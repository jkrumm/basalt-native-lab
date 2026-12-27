//! The probe app on the CEF runtime (bundled Chromium).

#[path = "../../app.rs"]
mod app;

#[tauri_runtime_cef::cef_entry_point]
fn main() {
    // As arms/tauri/cef: the mock keychain keeps a headless run from waiting on a prompt.
    let cef = tauri_runtime_cef::Cef::default().secret_storage(tauri_runtime_cef::SecretStorage::Mock);
    // PROBE_CEF_SWITCHES=a,b passes Chromium switches, to tell the engine's limits from the hidden window's.
    let switches = std::env::var("PROBE_CEF_SWITCHES").unwrap_or_default();
    let cef = cef.command_line_args(switches.split(',').filter(|s| !s.is_empty()).map(|s| {
        let (key, value) = s.split_once('=').map_or((s, None), |(k, v)| (k, Some(v.to_string())));
        (key.to_string(), value)
    }));
    app::run("cef", tauri::Builder::default().runtime(cef), tauri::generate_context!());
}
