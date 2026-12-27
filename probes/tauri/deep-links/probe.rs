// Deep links have no file of their own: tauri core delivers `RunEvent::Opened` (see ../app.rs) to a bundle whose
// Info.plist claims the scheme (../wry/Info.plist, ../cef/Info.plist).
