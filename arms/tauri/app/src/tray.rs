//! SH3: the menu bar extra. Its menu shows the photo and card counts and offers Open and Quit.

use tauri::{
    AppHandle, Manager,
    image::Image,
    menu::{Menu, MenuItem, PredefinedMenuItem},
    tray::{TrayIcon, TrayIconBuilder},
};

use crate::{
    menu::main_window,
    state::{Counts, Lab},
};

/// The tray's id.
pub const ID: &str = "lab";
/// Menu item id: show the main window.
pub const OPEN: &str = "tray.open";
/// Menu item id: quit.
pub const QUIT: &str = "tray.quit";
const PHOTOS: &str = "tray.photos";
const CARDS: &str = "tray.cards";

/// `10000` as `10,000`.
pub fn grouped(n: u64) -> String {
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

/// The two count lines.
pub fn labels(counts: Counts) -> (String, String) {
    (
        format!("{} photos", grouped(counts.photos)),
        format!("{} cards", grouped(counts.cards)),
    )
}

/// A 36 x 36 ring as a template image (black with alpha; macOS tints it for the menu bar).
pub fn glyph() -> Vec<u8> {
    const N: u32 = 36;
    let mut rgba = vec![0u8; (N * N * 4) as usize];
    let centre = (N as f32 - 1.0) / 2.0;
    for y in 0..N {
        for x in 0..N {
            let d = ((x as f32 - centre).powi(2) + (y as f32 - centre).powi(2)).sqrt();
            // an anti-aliased band between 9 and 15 px from the centre
            let alpha = (15.5 - d).clamp(0.0, 1.0).min((d - 8.5).clamp(0.0, 1.0));
            rgba[((y * N + x) * 4 + 3) as usize] = (alpha * 255.0) as u8;
        }
    }
    rgba
}

fn menu(app: &AppHandle, counts: Counts) -> tauri::Result<Menu<tauri::DynRuntime>> {
    let (photos, cards) = labels(counts);
    Menu::with_items(
        app,
        &[
            &MenuItem::with_id(app, PHOTOS, photos, false, None::<&str>)?,
            &MenuItem::with_id(app, CARDS, cards, false, None::<&str>)?,
            &PredefinedMenuItem::separator(app)?,
            &MenuItem::with_id(app, OPEN, "Open Basalt Lab", true, None::<&str>)?,
            &MenuItem::with_id(app, QUIT, "Quit Basalt Lab", true, None::<&str>)?,
        ],
    )
}

/// Builds the tray with the current counts.
pub fn build(app: &AppHandle, counts: Counts) -> tauri::Result<TrayIcon<tauri::DynRuntime>> {
    TrayIconBuilder::with_id(ID)
        .icon_templated(Image::new_owned(glyph(), 36, 36))
        .tooltip("Basalt Lab")
        .menu(&menu(app, counts)?)
        .show_menu_on_left_click(true)
        .build(app)
}

/// Rewrites the count lines from the database. The page calls it after a change that moves a count.
pub fn refresh(app: &AppHandle) {
    let lab = app.state::<Lab>();
    let Ok(counts) = lab.counts() else { return };
    let (Some(tray), Ok(menu)) = (app.tray_by_id(ID), menu(app, counts)) else {
        return;
    };
    let _ = tray.set_menu(Some(menu));
}

/// Shows and focuses the main window (tray Open, Dock click).
pub fn open(app: &AppHandle) {
    if let Some(window) = main_window(app) {
        let _ = window.show();
        let _ = window.unminimize();
        let _ = window.set_focus();
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn counts_are_grouped_by_thousands() {
        assert_eq!(grouped(0), "0");
        assert_eq!(grouped(800), "800");
        assert_eq!(grouped(10_000), "10,000");
        assert_eq!(grouped(1_234_567), "1,234,567");
    }

    #[test]
    fn the_tray_lists_photo_and_card_counts() {
        assert_eq!(
            labels(Counts {
                photos: 10_000,
                cards: 800
            }),
            ("10,000 photos".to_owned(), "800 cards".to_owned())
        );
    }

    #[test]
    fn the_glyph_is_a_ring() {
        let rgba = glyph();
        assert_eq!(rgba.len(), 36 * 36 * 4);
        let alpha = |x: usize, y: usize| rgba[(y * 36 + x) * 4 + 3];
        assert_eq!(alpha(0, 0), 0, "the corner is empty");
        assert_eq!(alpha(17, 17), 0, "the middle is empty");
        assert!(alpha(17, 4) > 200, "the band is drawn");
    }
}
