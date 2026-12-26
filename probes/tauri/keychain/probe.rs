//! The keychain has no core API and no first-party plugin: the `security-framework` crate binds it.

use security_framework::passwords::{delete_generic_password, get_generic_password, set_generic_password};
use tauri::{AppHandle, Manager};

pub fn run(app: &AppHandle) {
    let probe = app.state::<super::Probe>();
    let service = format!("basalt-probe-tauri-{}", probe.runtime);
    let set = set_generic_password(&service, "probe", b"round-trip");
    let got = get_generic_password(&service, "probe").map(|v| String::from_utf8_lossy(&v).into_owned());
    let del = delete_generic_password(&service, "probe");
    probe.say(format!("set {set:?}, get {got:?}, delete {del:?}"));
    probe.finish(app, i32::from(got.as_deref().ok() != Some("round-trip")));
}
