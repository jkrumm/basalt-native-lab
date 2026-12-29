//! Basalt Lab on Tauri 3 with the wry runtime (arm `tauri-wry`).

#[cfg(feature = "full-rate")]
mod full_rate;

fn main() {
    let app = lab_tauri::builder(lab_tauri::Engine::Wry).runtime(tauri_runtime_wry::Wry::default());
    let context = tauri::generate_context!();
    #[cfg(feature = "full-rate")]
    let (app, context) = {
        // The web view's configuration cannot change once it exists: the plugin creates the windows itself.
        let mut context = context;
        for window in &mut context.config_mut().app.windows {
            window.create = false;
        }
        (app.plugin(full_rate::plugin()), context)
    };
    lab_tauri::run(app, context).expect("tauri run");
}
