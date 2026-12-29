//! Basalt Lab on the iPhone: the Tauri arm's shell and frontend on wry. A trial to hold in the hand, not a measured arm.

use std::path::PathBuf;

/// Points the lab at this app's container: its root is not writable, `Library` is. The photos are the subset the bundle
/// carries (Tauri puts resources under `assets/`).
fn place_data() {
    let Some(home) = std::env::var_os("HOME").map(PathBuf::from) else {
        return;
    };
    let Some(bundle) = std::env::current_exe()
        .ok()
        .and_then(|exe| exe.parent().map(PathBuf::from))
    else {
        return;
    };
    let dataset = bundle.join("assets").join("dataset");
    // SAFETY: the first statement of the app, before any thread that could read the environment starts.
    unsafe {
        std::env::set_var("BASALT_LAB_HOME", home.join("Library").join("BasaltLab"));
        std::env::set_var("LAB_DATASET_DIR", dataset.join("images"));
        std::env::set_var("LAB_MANIFEST", dataset.join("manifest.json"));
    }
}

/// The app's entry point on the phone.
#[cfg_attr(mobile, tauri::mobile_entry_point)]
pub fn run() {
    place_data();
    let app = lab_tauri::builder(lab_tauri::Engine::Wry).runtime(tauri_runtime_wry::Wry::default());
    if let Err(e) = lab_tauri::run(app, tauri::generate_context!()) {
        eprintln!("lab: {e}");
        std::process::exit(1);
    }
}
