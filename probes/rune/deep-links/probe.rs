//! `App::on_open_url`: the bundle's Info.plist claims the scheme.

use rune::Tx;

pub fn opened(_: &mut crate::State, url: &str, _: &mut Tx) {
    crate::say(&format!("App::on_open_url {url}"));
    crate::finish(0);
}

pub fn poll(s: &mut crate::State, tx: &mut Tx) -> bool {
    if s.ticks > 200 {
        crate::say("no URL arrived");
        crate::finish(1);
    }
    tx.wake_after(std::time::Duration::from_millis(100));
    false
}
