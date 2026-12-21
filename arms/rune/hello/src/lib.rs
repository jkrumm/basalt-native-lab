//! Basalt Lab, Rune hello: the floor twin of the Rune arm and the spike's probe.
//!
//! One button, one text, a `virtual_rows` list of 10,000 rows, one `SystemMaterial::Glass` panel, and
//! four hand-written Theme JSON files (light, dark, light-contrast, dark-contrast) picked by
//! `KitEnv::of(cx)` (`dark`, `increased_contrast`). Scenes pin a combination for headless runs.
//! On macOS, after the first frame, it prints the class names of the NSWindow's view tree.

use std::borrow::Cow;

use rune::{App, AppSpec, Cx, El, GrowthSpec, SystemMaterial, Theme, col, el, row, text};
use rune::tok::type_;
use rune_kit_core::KitEnv;

const LIGHT: &str = include_str!("../themes/light.json");
const DARK: &str = include_str!("../themes/dark.json");
const LIGHT_CONTRAST: &str = include_str!("../themes/light-contrast.json");
const DARK_CONTRAST: &str = include_str!("../themes/dark-contrast.json");

const ROWS: usize = 10_000;
const ROW_HEIGHT: f32 = 28.0;

#[derive(Default)]
pub struct State {
    pub clicks: u32,
    /// A scene pins (dark, increased contrast); otherwise the window's environment decides.
    pub pinned: Option<(bool, bool)>,
    /// The combination the last view build resolved (for the unit test of the KitEnv path).
    seen: std::cell::Cell<(bool, bool)>,
    frames: u32,
    walked: bool,
    walked_late: bool,
    #[cfg(target_os = "macos")]
    fronted: bool,
}

/// The theme set for one combination.
pub fn theme(dark: bool, increased_contrast: bool) -> Theme {
    let src = match (dark, increased_contrast) {
        (false, false) => LIGHT,
        (true, false) => DARK,
        (false, true) => LIGHT_CONTRAST,
        (true, true) => DARK_CONTRAST,
    };
    Theme::from_json(src, dark).expect("hello theme JSON")
}

pub fn view(s: &State, cx: &mut Cx<State>) -> El {
    let env = KitEnv::of(cx);
    let (dark, contrast) = s.pinned.unwrap_or((env.dark, env.increased_contrast));
    s.seen.set((dark, contrast));
    let t = theme(dark, contrast);

    let title = text(format!("Basalt Lab hello. Clicks: {}", s.clicks))
        .key("title")
        .font(type_::TITLE)
        .color(t.color("text"));
    let caption = text(format!("dark={dark} contrast={contrast}"))
        .key("caption")
        .font(type_::BODY)
        .color(t.color("text-secondary"));
    let button = el()
        .key("button")
        .role("button")
        .label("Click")
        .focusable(true)
        .px(16.0)
        .py(8.0)
        .radius(t.num("radius-control"))
        .fill(t.color("accent"))
        .on_press(|s: &mut State| s.clicks += 1)
        .child(text("Click").font(type_::BODY).color(t.color("accent-text")));

    // The glass sits over the list, the way a floating control does.
    let glass = row()
        .key("glass")
        .gap(12.0)
        .px(16.0)
        .py(12.0)
        .radius(t.num("radius-panel"))
        .system_material(SystemMaterial::Glass)
        .child(title)
        .child(button);

    let row_color = t.color("text");
    let list = col()
        .key("rows")
        .w_full()
        .growth(GrowthSpec::default())
        .virtual_rows(
            ROWS,
            ROW_HEIGHT,
            |_: &State, i| Cow::Owned(format!("row-{i}")),
            move |_: &State, i| text(format!("Row {i}")).font(type_::BODY).color(row_color),
        );

    col()
        .w_full()
        .h_full()
        .gap(12.0)
        .px(16.0)
        .py(16.0)
        .fill(t.color("bg"))
        .child(glass)
        .child(caption)
        .child(col().scroll(Default::default()).grow(1.0).w_full().child(list))
}

fn poll(s: &mut State, t: f64, tx: &mut rune::Tx) -> bool {
    s.frames += 1;
    if std::env::var_os("HELLO_TRACE").is_some() && (s.frames <= 12 || s.frames % 60 == 0) {
        println!("poll frame {} t={t:.2}", s.frames);
    }
    // Once after the first frames are presented, and once more later, so a native view that a
    // later frame adds shows in the second walk.
    #[cfg(target_os = "macos")]
    if !s.fronted && t >= 0.5 && std::env::var_os("HELLO_FRONT").is_some() {
        s.fronted = true;
        walk::bring_to_front();
    }
    let due = if s.walked { s.frames >= 8 && t >= 4.0 && !s.walked_late } else { t >= 1.5 };
    if due {
        #[cfg(target_os = "macos")]
        {
            println!("view-walk at t={t:.2}s, frame {}", s.frames);
            walk::print_view_tree();
        }
        if s.walked { s.walked_late = true } else { s.walked = true }
    }
    // A static scene draws nothing more, so wake again until both walks are done; the probe then goes idle.
    if !s.walked_late {
        tx.wake_after(std::time::Duration::from_millis(500));
    }
    false
}

pub fn app() -> App<State> {
    let app: App<State> = App::new(AppSpec {
        scenes: &[
            ("light", |s| s.pinned = Some((false, false))),
            ("dark", |s| s.pinned = Some((true, false))),
            ("light-contrast", |s| s.pinned = Some((false, true))),
            ("dark-contrast", |s| s.pinned = Some((true, true))),
        ],
        poll: Some(poll),
        ..AppSpec::new("Basalt Lab hello (Rune)", (900.0, 600.0), State::default, view)
    });
    // A native material (NSGlassEffectView) sits under the drawn layer: macOS hosts one only in a
    // transparent window, else the element draws its fallback fill (crates/rune-shell system_material).
    #[cfg(target_os = "macos")]
    let app = app.transparent(true);
    app
}

pub fn start() {
    app().run();
}

/// C entrypoint for a SwiftUI or UIKit host that links this staticlib.
#[cfg(target_os = "ios")]
#[allow(unsafe_code)]
#[unsafe(no_mangle)]
pub extern "C" fn rune_hello_create_view() -> *mut std::ffi::c_void {
    rune::ios::view_app(app())
}

/// NSWindow.contentView walk by objc2: one class name per line, indented by depth.
#[cfg(target_os = "macos")]
mod walk {
    use objc2::MainThreadMarker;
    use objc2_app_kit::{NSApplication, NSView};

    fn visit(v: &NSView, depth: usize) {
        println!("view {}{}", "  ".repeat(depth), v.class().name().to_string_lossy());
        for sub in v.subviews().iter() {
            visit(&sub, depth + 1);
        }
    }

    /// Brings the app and its windows to the front, so the window is not occluded by others.
    pub fn bring_to_front() {
        let Some(mtm) = MainThreadMarker::new() else { return };
        let app = NSApplication::sharedApplication(mtm);
        for w in app.windows().iter() {
            // NSFloatingWindowLevel: above the document windows of other apps that cover the screen.
            w.setLevel(3);
            w.orderFrontRegardless();
        }
    }

    pub fn print_view_tree() {
        let Some(mtm) = MainThreadMarker::new() else {
            println!("view-walk: not on the main thread");
            return;
        };
        let app = NSApplication::sharedApplication(mtm);
        for (i, w) in app.windows().iter().enumerate() {
            println!(
                "window {i} {} visible={} occlusion={:?} key={}",
                w.class().name().to_string_lossy(),
                w.isVisible(),
                w.occlusionState(),
                w.isKeyWindow()
            );
            match w.contentView() {
                Some(cv) => visit(&cv, 0),
                None => println!("window {i} has no contentView"),
            }
            // The frame view above the content view holds siblings AppKit adds (glass, material views).
            // SAFETY: on the main thread (checked above); superview only reads the view hierarchy.
            if let Some(frame) = w.contentView().and_then(|cv| unsafe { cv.superview() }) {
                println!("frame {}", frame.class().name().to_string_lossy());
                for sub in frame.subviews().iter() {
                    visit(&sub, 1);
                }
            }
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use rune::{Env, Runtime};

    /// The window's environment (dark, increased contrast) reaches the view through `KitEnv::of`.
    #[test]
    fn the_environment_picks_one_of_four_theme_sets() {
        for dark in [false, true] {
            for contrast in [false, true] {
                let mut rt = Runtime::new(State::default(), view, (900.0, 600.0), Env::new(dark, 1.0));
                rt.set_system_increased_contrast(contrast);
                rt.frame(0.0);
                assert_eq!(rt.state.seen.get(), (dark, contrast));
            }
        }
    }

    #[test]
    fn the_four_sets_parse_and_differ_in_text_colour() {
        let mut colours = Vec::new();
        for dark in [false, true] {
            for contrast in [false, true] {
                let c = theme(dark, contrast).color("text");
                colours.push(format!("{:?}", c));
            }
        }
        colours.sort();
        colours.dedup();
        assert_eq!(colours.len(), 4);
    }

    #[test]
    fn a_press_counts_a_click() {
        let mut rt = Runtime::new(State::default(), view, (900.0, 600.0), Env::new(false, 1.0));
        rt.frame(0.0);
        let (x, y) = rt.find("button").expect("button");
        rt.pointer_down(x, y);
        rt.pointer_up(x, y);
        rt.frame(1.0 / 60.0);
        assert_eq!(rt.state.clicks, 1);
    }
}
