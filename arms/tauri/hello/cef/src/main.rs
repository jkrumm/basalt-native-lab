#[tauri_runtime_cef::cef_entry_point]
fn main() {
    // The lab stores no cookies or passwords: the mock keychain keeps a headless agent run from waiting on a
    // login-keychain prompt (a release build otherwise reads "<app> Safe Storage" at startup).
    let cef = tauri_runtime_cef::Cef::default().secret_storage(tauri_runtime_cef::SecretStorage::Mock);
    lab_hello_common::builder(lab_hello_common::Engine::Cef)
        .runtime(cef)
        .run(tauri::generate_context!())
        .expect("tauri run");
}
