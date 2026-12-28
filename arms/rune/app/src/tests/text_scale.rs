//! The iPhone's text size (iOS Dynamic Type) reaches the content; the tab bar keeps its size.

use rune::{ElementInfo, Env, Runtime};

use crate::{Screen, State, view};

/// `UIContentSizeCategoryAccessibilityLarge`: 33 points where the default draws 17.
const LARGE: f32 = 33.0 / 17.0;

fn element(rt: &mut Runtime<State>, key: &str) -> ElementInfo {
    rt.elements()
        .into_iter()
        .find(|e| e.key.as_deref() == Some(key))
        .unwrap_or_else(|| panic!("no {key}"))
}

fn height(rt: &mut Runtime<State>, key: &str) -> f32 {
    element(rt, key).rect[3]
}

#[test]
fn text_scale_grows_the_content_and_not_the_tabs() {
    let state = State {
        phone: true,
        screen: Screen::Theme,
        ..State::default()
    };
    let mut rt = Runtime::new(state, view, (393.0, 852.0), Env::new(false, 2.0));
    rt.frame(0.0);
    let line = height(&mut rt, "type-base");
    // The labels, not their bars: those have fixed heights.
    let bars = ["navbar-title", "nav-theme-label"];
    let before = bars.map(|key| height(&mut rt, key));
    rt.set_system_text_scale(LARGE);
    rt.frame(1.0);
    assert!(height(&mut rt, "type-base") > line * 1.8);
    assert_eq!(bars.map(|key| height(&mut rt, key)), before);
    // The stacked controls stay inside the window.
    for key in ["scheme-system", "contrast-system", "density-regular"] {
        let [x, _, w, _] = element(&mut rt, key).rect;
        assert!(x + w <= 393.0, "{key} ends at {}", x + w);
    }
}

#[test]
fn text_scale_stops_at_accessibility_large() {
    let state = State {
        phone: true,
        screen: Screen::Theme,
        ..State::default()
    };
    let mut rt = Runtime::new(state, view, (393.0, 852.0), Env::new(false, 2.0));
    rt.set_system_text_scale(LARGE);
    rt.frame(0.0);
    let line = height(&mut rt, "type-base");
    rt.set_system_text_scale(3.0);
    rt.frame(1.0);
    assert_eq!(height(&mut rt, "type-base"), line);
}
