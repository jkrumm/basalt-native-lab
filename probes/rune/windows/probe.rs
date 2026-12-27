//! Further windows share the app's state: `Tx::open_shared_window`.

use objc2::MainThreadMarker;
use objc2_app_kit::NSApplication;
use rune::{Cx, El, SharedWindowSpec, Tx, col, text};

fn second(_: &crate::State, _: &mut Cx<crate::State>) -> El {
    col().center().child(text("second"))
}

pub fn view(_: &crate::State, _: &mut Cx<crate::State>) -> El {
    col().center().child(text("first"))
}

pub fn poll(s: &mut crate::State, tx: &mut Tx) -> bool {
    if s.ticks == 2 {
        for i in 2..=3 {
            tx.open_shared_window(SharedWindowSpec::new(format!("w{i}"), format!("Probe {i}"), (300.0 + 20.0 * i as f32, 200.0), second));
        }
    }
    if s.ticks == 20 {
        let main = MainThreadMarker::new().expect("poll runs on the main thread");
        let windows = NSApplication::sharedApplication(main).windows();
        let mut listed: Vec<String> = windows
            .iter()
            .filter(|w| w.isVisible())
            .map(|w| format!("{} {}x{}", w.title(), w.frame().size.width, w.frame().size.height))
            .collect();
        listed.sort();
        crate::say(&format!("visible windows: {}", listed.join(", ")));
        crate::finish(i32::from(listed.len() != 3));
    }
    tx.wake_after(std::time::Duration::from_millis(100));
    false
}
