//! Basalt Lab on Tauri 3 with the wry runtime (arm `tauri-wry`).

fn main() {
    let app = lab_tauri::builder(lab_tauri::Engine::Wry).runtime(tauri_runtime_wry::Wry::default());
    lab_tauri::run(app, tauri::generate_context!()).expect("tauri run");
}
