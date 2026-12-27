//! SPEC T1 to T5: the settings reach the Kit and the tree.

use lab_rune::{
    Screen, State,
    theme::{Contrast, Density, Scheme},
    view,
};
use rune::{ElementInfo, Env, Runtime};
use rune_kit_core::KitEnv;

fn runtime(phone: bool) -> Runtime<State> {
    let mut state = State::default();
    state.phone = phone;
    state.screen = Screen::Theme;
    let size = if phone {
        (393.0, 852.0)
    } else {
        (1280.0, 800.0)
    };
    let mut rt = Runtime::new(state, view, size, Env::new(false, 2.0));
    rt.frame(0.0);
    rt
}

fn element(rt: &mut Runtime<State>, key: &str) -> ElementInfo {
    rt.elements()
        .into_iter()
        .find(|e| e.key.as_deref() == Some(key))
        .unwrap_or_else(|| panic!("no {key}"))
}

fn click(rt: &mut Runtime<State>, key: &str, t: f64) {
    let [x, y, w, h] = element(rt, key).target;
    rt.pointer_down(x + w / 2.0, y + h / 2.0);
    rt.pointer_up(x + w / 2.0, y + h / 2.0);
    rt.frame(t);
}

#[test]
fn theme_scheme_switch_updates_kit() {
    for phone in [false, true] {
        let mut rt = runtime(phone);
        let light = rt.state.kit(KitEnv::new(false)).c.page;
        let drawn = element(&mut rt, "theme-preview").fill;
        assert_eq!(drawn, light);
        click(&mut rt, "scheme-dark", 1.0);
        assert_eq!(rt.state.settings.scheme, Scheme::Dark);
        // The forced scheme wins over a light window.
        let dark = rt.state.kit(KitEnv::new(false)).c.page;
        assert_ne!(dark, light);
        assert_eq!(element(&mut rt, "theme-preview").fill, dark);
        click(&mut rt, "contrast-on", 2.0);
        assert_eq!(rt.state.settings.contrast, Contrast::On);
        let strong = rt.state.kit(KitEnv::new(false));
        click(&mut rt, "contrast-off", 3.0);
        let plain = rt.state.kit(KitEnv::new(false).increased_contrast(true));
        assert_ne!(strong.c.text_muted, plain.c.text_muted);
    }
}

#[test]
fn theme_accent_follows() {
    let mut rt = runtime(false);
    let blue = rt.state.kit(KitEnv::new(false)).c.bg_accent;
    let drawn = element(&mut rt, "swatch-brand.brand-fill").fill;
    assert_eq!(drawn, blue);
    click(&mut rt, "accent-violet", 1.0);
    let violet = rt.state.kit(KitEnv::new(false)).c.bg_accent;
    assert_ne!(violet, blue);
    assert_eq!(element(&mut rt, "swatch-brand.brand-fill").fill, violet);
    // The swatch shows the colour the accent draws with, increased contrast included.
    click(&mut rt, "contrast-on", 2.0);
    let strong = rt.state.kit(KitEnv::new(false)).c.bg_accent;
    assert_eq!(element(&mut rt, "accent-violet").fill, strong);
    click(&mut rt, "contrast-off", 3.0);
    click(&mut rt, "accent-blue", 4.0);
    assert_eq!(rt.state.kit(KitEnv::new(false)).c.bg_accent, blue);
}

#[test]
fn theme_density_scales_metrics() {
    let mut rt = runtime(false);
    let height = |rt: &mut Runtime<State>, key| element(rt, key).rect[3];
    let regular = rt
        .state
        .kit(KitEnv::new(false))
        .metrics
        .field
        .expect("the density sets the field metrics");
    let (button, swatch) = (
        height(&mut rt, "scheme-setting"),
        height(&mut rt, "role-ink.ink"),
    );
    click(&mut rt, "density-compact", 1.0);
    assert_eq!(rt.state.settings.density, Density::Compact);
    let compact = rt
        .state
        .kit(KitEnv::new(false))
        .metrics
        .field
        .expect("the density sets the field metrics");
    assert!(compact.height < regular.height);
    assert!(compact.padding_x < regular.padding_x);
    assert!(height(&mut rt, "scheme-setting") < button);
    assert!(height(&mut rt, "role-ink.ink") < swatch);
}

/// The Mac bars' tint is drawn over their glass: a fill on the material element itself is never drawn, so it sits on a
/// child that covers it.
#[test]
fn theme_glass_tints_the_bars_over_the_material() {
    let mut rt = runtime(false);
    let k = rt.state.kit(KitEnv::new(false));
    for (key, tint) in [("toolbar", k.c.page), ("sidebar-pane", k.c.layer_01)] {
        let bar = element(&mut rt, key);
        assert_eq!(bar.fill, tint.alpha(0.6), "{key}");
        let glass = rt.elements()[bar.parent.expect("a bar has a parent")].rect;
        assert_eq!(glass, bar.rect, "{key}");
    }
}

/// T4 where the Mac has no system material: the palette, a menu and the find bar are frosted with glass on, solid off.
#[test]
fn theme_glass_frosts_floating_surfaces() {
    for glass in [true, false] {
        let mut state = State::default();
        state.settings.glass = glass;
        crate::board::demo(&mut state);
        state.board.palette = true;
        state.board.column_menu = Some(0);
        let mut rt = Runtime::new(state, view, (1280.0, 800.0), Env::new(false, 2.0));
        rt.frame(0.0);
        for key in ["palette", "column-menu-0-menu"] {
            let blur = element(&mut rt, key).backdrop_blur;
            assert_eq!(blur > 0.0, glass, "{key} with glass {glass}: {blur}");
        }
        rt.update(|s, tx| {
            s.screen = Screen::Reader;
            s.open_find(tx);
        });
        rt.frame(0.1);
        let blur = element(&mut rt, "find-bar").backdrop_blur;
        assert_eq!(blur > 0.0, glass, "find bar with glass {glass}: {blur}");
    }
}
