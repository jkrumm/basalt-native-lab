//! Further windows are core API.

use tauri::{AppHandle, Manager, WebviewUrl, WebviewWindowBuilder};

pub fn run(app: &AppHandle) -> tauri::Result<()> {
    for i in 2..=3 {
        WebviewWindowBuilder::new(app, format!("w{i}"), WebviewUrl::App("blank.html".into()))
            .title(format!("Probe {i}"))
            .inner_size(300.0 + 20.0 * f64::from(i), 200.0)
            .build()?;
    }
    let handle = app.clone();
    std::thread::spawn(move || {
        std::thread::sleep(std::time::Duration::from_secs(2));
        let probe = handle.state::<super::Probe>();
        let mut listed: Vec<String> = handle
            .webview_windows()
            .values()
            .map(|w| {
                let size = w.inner_size().map(|s| format!("{}x{}", s.width, s.height));
                format!("{} {} visible={:?}", w.title().unwrap_or_else(|e| e.to_string()), size.unwrap_or_else(|e| e.to_string()), w.is_visible())
            })
            .collect();
        listed.sort();
        probe.say(format!("windows: {}", listed.join(", ")));
        probe.finish(&handle, i32::from(listed.len() != 3));
    });
    Ok(())
}
