//! `rune::Tray` is a real `NSStatusItem`.

use rune::{Tray, TrayIcon, TrayItem, TraySpec, Tx};

pub fn poll(s: &mut crate::State, tx: &mut Tx) -> bool {
    if s.ticks == 2 {
        let spec = TraySpec::new("dev.basaltlab.probe.rune", "Lab 3", TrayIcon::rgba(18, 18, vec![255; 18 * 18 * 4]))
            .menu(vec![
                TrayItem::Action { id: "open".into(), label: "Open".into(), enabled: true },
                TrayItem::Action { id: "quit".into(), label: "Quit".into(), enabled: true },
            ]);
        match Tray::new(spec, |_| {}) {
            Ok(tray) => {
                tray.set_title("Lab 3");
                s.tray = Some(tray);
            }
            Err(error) => {
                crate::say(&format!("tray failed: {error}"));
                crate::finish(1);
            }
        }
    }
    if s.ticks == 15 {
        let rect = s.tray.as_ref().and_then(Tray::rect);
        crate::say(&format!("tray built with title \"Lab 3\" and a two-item menu; rect {rect:?}"));
        crate::finish(i32::from(rect.is_none()));
    }
    tx.wake_after(std::time::Duration::from_millis(100));
    false
}
