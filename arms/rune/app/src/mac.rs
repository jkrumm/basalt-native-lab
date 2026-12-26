//! The Mac's window, menu bar and menu bar extra (SH3, SH4).

use std::cell::RefCell;

use rune::{App, AppHandle, Chrome, Tray, TrayEvent, TrayIcon, TrayItem, TraySpec};

use crate::{State, actions, headless, port::Counts, spec};

thread_local! {
    /// The menu bar extra, owned by the main thread that built it; `sync_tray` keeps its label current.
    static TRAY: RefCell<Option<Tray>> = const { RefCell::new(None) };
    /// The app and the card actions its menu bar shows as allowed.
    static MENU: RefCell<Option<(AppHandle<State>, Vec<bool>)>> = const { RefCell::new(None) };
}

/// Sets the menu bar again when what the card actions allow has changed.
pub(crate) fn sync_menu(s: &State) {
    MENU.with(|slot| {
        let mut slot = slot.borrow_mut();
        let Some((handle, shown)) = slot.as_mut() else {
            return;
        };
        let enabled: Vec<bool> = actions::card_actions().map(|(a, _)| a.enabled(s)).collect();
        if *shown == enabled {
            return;
        }
        match handle.set_menu(actions::menu_items_for(s)) {
            Ok(()) => *shown = enabled,
            Err(e) => eprintln!("lab: menu: {e}"),
        }
    });
}

pub fn run(state: State) {
    let counts = state.counts; // A native material sits under the drawn layer only in a transparent window (docs/spikes/rune.md), which the
    // Liquid Glass of SH8 and T4 needs later; the content panes paint their own fill.
    let mut app = App::new(spec())
        .with_state(state)
        .transparent(true)
        .chrome(Chrome {
            full_size_content: true,
            traffic_lights: Some((18.0, 17.0)),
            drag_regions: true,
        });
    // All on until the first frame: `sync_menu` then turns off what is not allowed.
    for item in actions::menu_items() {
        app = app.menu_item(item);
    }
    if headless() {
        return app.run();
    }
    app = app.keep_running();
    let handle = app.handle();
    crate::open_due_on_click(handle.clone());
    MENU.with(|slot| *slot.borrow_mut() = Some((handle.clone(), Vec::new())));
    let spec = TraySpec::new("com.jkrumm.basaltlab.rune.mac", "Basalt Lab", icon())
        .tooltip(tray_label(counts))
        .menu_on_primary_click(true)
        .menu(tray_menu(counts));
    let tray = Tray::new(spec, move |event| {
        if let TrayEvent::Menu(id) = event {
            match id.as_str() {
                "open" => handle.open(),
                "quit" => handle.quit(),
                _ => {}
            }
        }
    });
    let tray = tray.map_err(|e| eprintln!("lab: tray: {e}")).ok();
    TRAY.with(|slot| *slot.borrow_mut() = tray);
    app.run();
    drop(TRAY.with(|slot| slot.take()));
}

/// `10,000 photos, 800 cards`.
pub(crate) fn tray_label(counts: Counts) -> String {
    format!(
        "{} photos, {} cards",
        grouped(counts.photos),
        grouped(counts.cards)
    )
}

/// The menu: the counts (a line that does nothing), a separator, Open and Quit.
fn tray_menu(counts: Counts) -> Vec<TrayItem> {
    vec![
        TrayItem::Action {
            id: "counts".into(),
            label: tray_label(counts),
            enabled: false,
        },
        TrayItem::Separator,
        TrayItem::Action {
            id: "open".into(),
            label: "Open Basalt Lab".into(),
            enabled: true,
        },
        TrayItem::Action {
            id: "quit".into(),
            label: "Quit Basalt Lab".into(),
            enabled: true,
        },
    ]
}

/// Shows new counts in the menu bar extra: its tooltip and the first line of its menu. A headless run has no tray.
pub(crate) fn sync_tray(counts: Counts) {
    TRAY.with(|slot| {
        if let Some(tray) = slot.borrow().as_ref() {
            tray.set_tooltip(tray_label(counts));
            tray.set_menu(tray_menu(counts));
        }
    });
}

fn grouped(n: u64) -> String {
    let digits = n.to_string();
    let mut out = String::new();
    for (i, c) in digits.chars().enumerate() {
        if i > 0 && (digits.len() - i).is_multiple_of(3) {
            out.push(',');
        }
        out.push(c);
    }
    out
}

/// A ring as a template image: black with alpha, macOS tints it for the menu bar.
fn icon() -> TrayIcon {
    const N: u32 = 36;
    let mut rgba = vec![0u8; (N * N * 4) as usize];
    let centre = (N as f32 - 1.0) / 2.0;
    for y in 0..N {
        for x in 0..N {
            let d = ((x as f32 - centre).powi(2) + (y as f32 - centre).powi(2)).sqrt();
            let alpha = (15.5 - d).clamp(0.0, 1.0).min((d - 8.5).clamp(0.0, 1.0));
            rgba[((y * N + x) * 4 + 3) as usize] = (alpha * 255.0) as u8;
        }
    }
    TrayIcon::rgba(N, N, rgba).template(true)
}
