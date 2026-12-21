//! Basalt Lab on Tauri 3 with the CEF runtime (arm `tauri-cef`).

#[tauri_runtime_cef::cef_entry_point]
fn main() {
    // The lab stores no cookies or passwords: the mock keychain keeps a headless agent run from waiting on a
    // login-keychain prompt (a release build otherwise reads "<app> Safe Storage" at startup).
    let cef = tauri_runtime_cef::Cef::default().secret_storage(tauri_runtime_cef::SecretStorage::Mock);
    let app = lab_tauri::builder(lab_tauri::Engine::Cef).runtime(cef);
    lab_tauri::run(app, tauri::generate_context!()).expect("tauri run");
}
