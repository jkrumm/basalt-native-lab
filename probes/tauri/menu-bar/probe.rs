//! The menu bar extra is in core behind the `tray-icon` feature.

use tauri::{
    AppHandle, Manager,
    image::Image,
    menu::{Menu, MenuItem},
    tray::TrayIconBuilder,
};

pub fn run(app: &AppHandle) -> tauri::Result<()> {
    let menu = Menu::with_items(
        app,
        &[
            &MenuItem::with_id(app, "open", "Open", true, None::<&str>)?,
            &MenuItem::with_id(app, "quit", "Quit", true, None::<&str>)?,
        ],
    )?;
    let tray = TrayIconBuilder::with_id("probe")
        .icon(Image::new_owned(vec![255; 18 * 18 * 4], 18, 18))
        .title("Lab 3")
        .menu(&menu)
        .build(app)?;
    let handle = app.clone();
    std::thread::spawn(move || {
        std::thread::sleep(std::time::Duration::from_secs(1));
        let probe = handle.state::<super::Probe>();
        let rect = tray.rect();
        probe.say(format!("tray built with title \"Lab 3\" and a two-item menu; rect {rect:?}"));
        probe.finish(&handle, i32::from(rect.is_err()));
    });
    Ok(())
}
