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
