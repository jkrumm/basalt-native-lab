//! No share API in core and no first-party desktop plugin: AppKit bound through objc2.

#![allow(deprecated)]

use objc2::{rc::Retained, runtime::AnyObject};
use objc2_app_kit::NSSharingService;
use objc2_foundation::{NSArray, NSString, NSURL};
use tauri::{AppHandle, Manager};

pub fn run(app: &AppHandle) {
    let probe = app.state::<super::Probe>();
    let path = probe.fixtures.join("page.pdf");
    let url = NSURL::fileURLWithPath(&NSString::from_str(&path.to_string_lossy()));
    let item: Retained<AnyObject> = url.into();
    let items = NSArray::from_retained_slice(&[item]);
    // SAFETY: the array holds one NSURL, which is what the services query takes.
    let services = unsafe { NSSharingService::sharingServicesForItems(&items) };
    let names: Vec<String> = services.iter().map(|s| s.title().to_string()).collect();
    probe.say(format!("services for page.pdf: {}", names.join(", ")));
    probe.finish(app, i32::from(names.is_empty()));
}
