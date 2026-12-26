//! The probe app on the CEF runtime (bundled Chromium).

#[path = "../../app.rs"]
mod app;

#[tauri_runtime_cef::cef_entry_point]
fn main() {
    // As arms/tauri/cef: the mock keychain keeps a headless run from waiting on a prompt.
    let cef = tauri_runtime_cef::Cef::default().secret_storage(tauri_runtime_cef::SecretStorage::Mock);
    app::run("cef", tauri::Builder::default().runtime(cef), tauri::generate_context!());
}
