//! The commands the page calls, and the one dispatcher the menu, the tray and the page share.

use std::sync::Arc;

use serde::Serialize;
use tauri::{AppHandle, Emitter, State, Theme, WebviewWindow};

#[cfg(not(target_os = "ios"))]
use crate::tray;
use crate::{
    actions::{self, EVENT},
    image,
    port::{Control, Screen},
    runner,
    signpost::{self, Signpost},
    state::{Counts, Engine, Lab},
};

/// What the page needs from the launch arguments.
#[derive(Debug, Serialize)]
pub struct PortView {
    /// The screen to open first.
    pub goto: Option<Screen>,
    /// The control the page takes part in (stall, input delay; ballast is Rust's alone).
    pub control: Option<Control>,
    /// The window carries the system's Liquid Glass behind the page (wry; the CEF webview is opaque).
    #[serde(rename = "windowGlass")]
    pub window_glass: bool,
}

/// The origin of the `lab` scheme in the form this runtime serves.
#[tauri::command]
pub fn lab_image_base(lab: State<'_, Lab>) -> String {
    image::origin(lab.engine)
}

/// The launch arguments.
#[tauri::command]
pub fn lab_port(lab: State<'_, Lab>) -> PortView {
    PortView {
        goto: lab.port.goto,
        control: lab.port.control,
        window_glass: lab.engine == Engine::Wry && cfg!(target_os = "macos"),
    }
}

/// The photo and card counts.
#[tauri::command]
pub fn lab_counts(lab: State<'_, Lab>) -> Result<CountsView, String> {
    lab.counts().map(Into::into).map_err(|e| e.to_string())
}

/// The counts as the page reads them.
#[derive(Debug, Serialize)]
pub struct CountsView {
    /// Photos in the catalogue.
    pub photos: u64,
    /// Cards on the board.
    pub cards: u64,
}

impl From<Counts> for CountsView {
    fn from(c: Counts) -> Self {
        Self {
            photos: c.photos,
            cards: c.cards,
        }
    }
}

/// Emits `lab.ready` or `lab.presented`.
#[tauri::command]
pub fn lab_signpost(name: String) -> Result<(), String> {
    let signpost = Signpost::parse(&name).ok_or_else(|| format!("unknown signpost {name:?}"))?;
    signpost::emit(signpost);
    // In the arm's log, so a harness that saw no signpost can tell a page that never posted from a lost post.
    if signpost == Signpost::Ready {
        eprintln!("lab: lab.ready posted");
    }
    Ok(())
}

/// The stall control: milliseconds the page holds its thread for this frame.
#[tauri::command]
pub fn lab_control_stall(lab: State<'_, Lab>) -> u64 {
    let ms = lab.stall_ms();
    if ms > 0 {
        signpost::emit(Signpost::Stall);
    }
    ms
}

/// The input-delay control: milliseconds the page holds the reaction to an input.
#[tauri::command]
pub fn lab_control_input_delay(lab: State<'_, Lab>) -> u64 {
    lab.input_delay_ms()
}

/// Rewrites the tray's counts.
#[tauri::command]
pub fn lab_refresh_tray(app: AppHandle) {
    #[cfg(not(target_os = "ios"))]
    tray::refresh(&app);
    #[cfg(target_os = "ios")]
    let _ = app;
}

/// The grid's thumbnail cells of size `edge`: which still have a cell and which are on screen.
#[tauri::command]
pub fn lab_thumb_window(
    pool: State<'_, Arc<image::Pool>>,
    edge: u32,
    mounted: Vec<String>,
    visible: Vec<String>,
) {
    pool.window(edge, mounted, visible);
}

/// Runs an action Rust owns (the page's palette reaches the same code as the menu).
#[tauri::command]
pub fn lab_run_action(app: AppHandle, id: String) -> Result<(), String> {
    if dispatch(&app, &id) {
        Ok(())
    } else {
        Err(format!("unknown action {id:?}"))
    }
}

/// Runs the item of the menu bar or the tray with `id`: what Rust owns runs here, the rest goes to the page as
/// `lab-action`. Returns whether the id is known.
pub fn dispatch(app: &AppHandle, id: &str) -> bool {
    match id {
        actions::QUIT => app.exit(0),
        #[cfg(not(target_os = "ios"))]
        tray::QUIT => app.exit(0),
        #[cfg(not(target_os = "ios"))]
        tray::OPEN => tray::open(app),
        actions::RUN_MEASUREMENT => match runner::start(std::env::var_os("LAB_RUNNER"), arm(app)) {
            None => eprintln!("lab: LAB_RUNNER is not set, nothing to run"),
            Some(Err(e)) => eprintln!("lab: LAB_RUNNER failed to start: {e}"),
            Some(Ok(_)) => {}
        },
        known if actions::table().actions.iter().any(|a| a.id == known) => {
            let _ = app.emit(EVENT, known);
        }
        _ => return false,
    }
    true
}

/// The title bar takes the page's scheme: `light` and `dark` pin the window, `auto` leaves it to the system.
#[tauri::command]
pub fn lab_window_theme(window: WebviewWindow, scheme: String) -> Result<(), String> {
    window
        .set_theme(theme_of(&scheme)?)
        .map_err(|e| e.to_string())
}

/// The window theme a page scheme names; `None` follows the system.
pub fn theme_of(scheme: &str) -> Result<Option<Theme>, String> {
    match scheme {
        "light" => Ok(Some(Theme::Light)),
        "dark" => Ok(Some(Theme::Dark)),
        "auto" => Ok(None),
        other => Err(format!("unknown scheme {other:?}")),
    }
}

fn arm(app: &AppHandle) -> &'static str {
    use tauri::Manager;
    app.state::<Lab>().engine.arm()
}

#[cfg(test)]
#[path = "tests/commands.rs"]
mod tests;
