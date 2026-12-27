//! `Tx::share` opens the system share picker: built in.

use objc2::MainThreadMarker;
use objc2_app_kit::NSApplication;
use rune::{Share, Tx};

pub fn poll(s: &mut crate::State, tx: &mut Tx) -> bool {
    if s.ticks == 2 {
        tx.share(Share::new().file(crate::fixture("page.pdf")), "root", |_: &mut crate::State, result, _| {
            crate::say(&format!("Tx::share answered {result:?}"));
            crate::finish(0);
        });
        crate::say("Tx::share called with page.pdf");
    }
    if s.ticks == 40 {
        let main = MainThreadMarker::new().expect("poll runs on the main thread");
        let windows = NSApplication::sharedApplication(main).windows();
        let classes: Vec<String> = windows.iter().map(|w| w.class().name().to_string_lossy().into_owned()).collect();
        crate::say(&format!("no answer yet; windows: {}", classes.join(", ")));
        crate::finish(0);
    }
    tx.wake_after(std::time::Duration::from_millis(100));
    false
}
