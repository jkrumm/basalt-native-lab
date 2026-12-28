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
fn large_text_gives_a_card_title_two_lines_of_the_card() {
    // xxxL, the first size above the stacking threshold, and the largest one drawn.
    for scale in [23.0 / 17.0, LARGE] {
        let mut state = State {
            phone: true,
            ..State::default()
        };
        crate::board::demo(&mut state);
        let card = state.board.cards[0][0].clone();
        let mut rt = Runtime::new(state, view, (393.0, 852.0), Env::new(false, 2.0));
        rt.set_system_text_scale(scale);
        rt.frame(0.0);
        let elements = rt.elements();
        let find = |wanted: &str| {
            elements
                .iter()
                .find(|e| e.text.as_deref() == Some(wanted))
                .unwrap_or_else(|| panic!("no {wanted}"))
                .rect
        };
        let row = element(&mut rt, &format!("card-{}", card.id)).rect;
        let badge = element(&mut rt, &format!("estimate-{}", card.id)).rect;
        let (title, label) = (find(&card.title), find(&card.label));
        if scale == LARGE {
            assert!(title[3] > label[3] * 2.5, "one line: {title:?}");
        }
        assert!(title[2] > 140.0, "title {title:?}");
        assert!(title[1] >= row[1], "title above its card: {title:?}");
        assert!(
            badge[1] >= title[1] + title[3] && badge[1] + badge[3] <= row[1] + row[3] - 8.0,
            "estimate {badge:?} outside the card {row:?}"
        );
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
