//! No keychain API in Rune: the `security-framework` crate binds it.

use security_framework::passwords::{delete_generic_password, get_generic_password, set_generic_password};

pub fn run() -> ! {
    let service = "basalt-probe-rune";
    let set = set_generic_password(service, "probe", b"round-trip");
    let got = get_generic_password(service, "probe").map(|v| String::from_utf8_lossy(&v).into_owned());
    let del = delete_generic_password(service, "probe");
    crate::say(&format!("set {set:?}, get {got:?}, delete {del:?}"));
    crate::finish(i32::from(got.as_deref().ok() != Some("round-trip")))
}
