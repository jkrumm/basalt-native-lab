//! The probe app on the wry runtime (the system WebKit).

#[path = "../../app.rs"]
mod app;

fn main() {
    app::run("wry", tauri::Builder::default().runtime(tauri_runtime_wry::Wry::default()), tauri::generate_context!());
}
