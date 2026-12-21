fn main() {
    lab_hello_common::builder(lab_hello_common::Engine::Wry)
        .runtime(tauri_runtime_wry::Wry::default())
        .run(tauri::generate_context!())
        .expect("tauri run");
}
