//! SPEC SH6 and SH7 on headless trees: the spring's parameters and the shared element in both directions.

use lab_rune::{Screen, State, motion::SELECTION_SPRING, photos::Photos, view};
use rune::{Env, Key, KeyEvent, Runtime};

#[test]
fn motion_spring_params() {
    // Response is the spring's duration, the damping fraction one minus its bounce.
    assert!((SELECTION_SPRING.duration - 0.35).abs() < 1e-4);
    assert!((1.0 - SELECTION_SPRING.bounce - 0.85).abs() < 1e-4);
}

fn width(rt: &Runtime<State>, key: &str) -> f32 {
    rt.presented(key).unwrap_or_else(|| panic!("no {key}")).0[2]
}

const STEP: f64 = 1.0 / 120.0;

/// One flight: the element `key` starts near `from` wide, not at its own size. `frame` takes the time since the last one.
fn assert_flies(rt: &mut Runtime<State>, key: &str, from: f32) {
    rt.frame(STEP);
    let start = width(rt, key);
    for _ in 0..240 {
        rt.frame(STEP);
    }
    let rest = width(rt, key);
    assert!(
        (start - from).abs() < (start - rest).abs(),
        "{key} starts {start} wide: from {from}, rest {rest}"
    );
}

/// The viewer image and the thumbnail share one id: each starts where the other was.
#[test]
fn motion_matched_viewer() {
    for (phone, size) in [(false, (1280.0, 800.0)), (true, (393.0, 852.0))] {
        let mut state = State::default();
        state.screen = Screen::Photos;
        state.phone = phone;
        state.photos = Photos::placeholders(100);
        let mut rt = Runtime::new(state, view, size, Env::new(false, 2.0));
        rt.frame(0.0);
        let cell = width(&rt, "photo-5");
        let (x, y) = rt.find("photo-5").expect("cell");
        rt.pointer_down(x, y);
        rt.pointer_up(x, y);
        if !phone {
            rt.frame(STEP);
            rt.pointer_down(x, y);
            rt.pointer_up(x, y);
        }
        assert_flies(&mut rt, "viewer-photo", cell);
        assert!(rt.state.photos.viewing, "phone {phone}");
        let shown = width(&rt, "viewer-photo");
        if phone {
            rt.update(|s, _| s.photos.viewing = false);
        } else {
            let escape = KeyEvent {
                key: Key::Escape,
                mods: Default::default(),
            };
            rt.update(|s, tx| assert!(lab_rune::photos::key(s, &escape, tx)));
        }
        assert!(!rt.state.photos.viewing);
        assert_flies(&mut rt, "photo-5", shown);

        // A grid that reflows is no shared element: the thumbnail lands at once.
        rt.set_viewport((size.0 * 0.7, size.1), 2.0);
        rt.frame(STEP);
        let first = rt.presented("photo-5").expect("cell").0;
        for _ in 0..240 {
            rt.frame(STEP);
        }
        assert_eq!(
            rt.presented("photo-5").expect("cell").0,
            first,
            "phone {phone}"
        );
    }
}
