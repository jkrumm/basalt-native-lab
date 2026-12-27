//! No share API in core and no first-party desktop plugin: AppKit bound through objc2. The probe lists the services for
//! the file, opens the system picker from the webview window and lists what AppKit put up.

#![allow(deprecated)]

use std::time::Duration;

use objc2::{AnyThread, MainThreadMarker, rc::Retained, runtime::AnyObject};
use objc2_app_kit::{NSApplication, NSSharingService, NSSharingServicePicker, NSView};
use objc2_foundation::{NSArray, NSRect, NSRectEdge, NSString, NSURL};
use tauri::{AppHandle, Manager};

pub fn run(app: &AppHandle) {
    let handle = app.clone();
    std::thread::spawn(move || {
        for (pause, step) in [(2, open as fn(&AppHandle)), (3, list)] {
            std::thread::sleep(Duration::from_secs(pause));
            let inner = handle.clone();
            if let Err(error) = handle.run_on_main_thread(move || step(&inner)) {
                handle.state::<super::Probe>().say(format!("main thread: {error}"));
                handle.state::<super::Probe>().finish(&handle, 1);
            }
        }
    });
}

fn open(app: &AppHandle) {
    let probe = app.state::<super::Probe>();
    let path = probe.fixtures.join("page.pdf");
    let url = NSURL::fileURLWithPath(&NSString::from_str(&path.to_string_lossy()));
    let item: Retained<AnyObject> = url.into();
    let items = NSArray::from_retained_slice(&[item]);
    // SAFETY: the array holds one NSURL, which is what the services query takes.
    let services = unsafe { NSSharingService::sharingServicesForItems(&items) };
    let names: Vec<String> = services.iter().map(|s| s.title().to_string()).collect();
    probe.say(format!("services for page.pdf: {}", names.join(", ")));
    let Some(view) = app.webview_windows().values().next().and_then(|w| w.ns_view().ok()) else {
        probe.say("no window to open the picker from");
        probe.finish(app, 1);
        return;
    };
    // SAFETY: the pointer is the live content view of this app's window, used on the main thread.
    let view = unsafe { &*view.cast::<NSView>() };
    // SAFETY: one NSURL, an item AppKit can share.
    let picker = unsafe { NSSharingServicePicker::initWithItems(NSSharingServicePicker::alloc(), &items) };
    picker.showRelativeToRect_ofView_preferredEdge(NSRect::ZERO, view, NSRectEdge::MinY);
}

fn list(app: &AppHandle) {
    let probe = app.state::<super::Probe>();
    let Some(main) = MainThreadMarker::new() else {
        probe.say("not on the main thread");
        probe.finish(app, 1);
        return;
    };
    let windows: Vec<String> = NSApplication::sharedApplication(main)
        .windows()
        .iter()
        .filter(|w| w.isVisible())
        .map(|w| w.class().name().to_string_lossy().into_owned())
        .collect();
    let opened = windows.iter().any(|class| class.contains("Popover"));
    let seen = if opened { "picker shown" } else { "no picker window seen" };
    probe.say(format!("{seen}; visible windows: {}", windows.join(", ")));
    probe.finish(app, i32::from(!opened));
}
