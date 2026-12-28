// Every headless test is one binary: each test binary links the whole of Rune (about 1.2 GiB) and cargo links one per job.
mod board;
// The four screen modules were integration tests, outside the crate, where this lint does not fire on `State`.
#[expect(
    clippy::field_reassign_with_default,
    reason = "State is set up field by field"
)]
mod motion;
#[expect(
    clippy::field_reassign_with_default,
    reason = "State is set up field by field"
)]
mod photos;
#[expect(
    clippy::field_reassign_with_default,
    reason = "State is set up field by field"
)]
mod reader;
mod text_scale;
#[expect(
    clippy::field_reassign_with_default,
    reason = "State is set up field by field"
)]
mod theme;

use rune::{ElementInfo, Env, Runtime};

use crate::{
    Screen, State, actions,
    port::{self, Args, Control, Counts, Runner, Stamps},
    view,
};

fn runtime(phone: bool) -> Runtime<State> {
    let state = State {
        phone,
        ..State::default()
    };
    let size = if phone {
        (393.0, 852.0)
    } else {
        (1280.0, 800.0)
    };
    let mut rt = Runtime::new(state, view, size, Env::new(false, 2.0));
    if phone {
        rt.set_safe_area([59.0, 0.0, 34.0, 0.0]);
    }
    rt.frame(0.0);
    rt
}

fn names(elements: &[ElementInfo]) -> Vec<String> {
    elements
        .iter()
        .filter_map(|e| e.text.clone().or_else(|| e.label.clone()))
        .collect()
}

fn tap(rt: &mut Runtime<State>, key: &str, t: f64) {
    let (x, y) = rt.find(key).unwrap_or_else(|| panic!("no {key}"));
    rt.pointer_down(x, y);
    rt.pointer_up(x, y);
    rt.frame(t);
}

fn assert_names_screens(phone: bool) {
    let mut rt = runtime(phone);
    let found = names(&rt.elements());
    for screen in Screen::ALL {
        assert!(
            found.iter().any(|n| n == screen.title()),
            "{} missing: {found:?}",
            screen.title()
        );
    }
    for (i, screen) in Screen::ALL.into_iter().enumerate().skip(1) {
        tap(&mut rt, screen.nav_key(), i as f64);
        assert_eq!(rt.state.screen, screen);
        assert!(rt.find(&format!("screen-{}", screen.name())).is_some());
    }
}

#[test]
fn shell_mac_tree_names_the_four_screens() {
    assert_names_screens(false);
}

#[test]
fn shell_phone_tree_names_the_four_screens() {
    assert_names_screens(true);
}

#[test]
fn shell_phone_sheet_opens_at_medium_and_large_reaches_the_safe_area() {
    let height = |rt: &Runtime<State>| {
        rt.elements()
            .iter()
            .find(|e| e.key.as_deref() == Some("details-sheet"))
            .expect("sheet")
            .target[3]
    };
    let mut rt = runtime(true);
    tap(&mut rt, "nav-reader", 0.5);
    tap(&mut rt, "contents-open", 1.0);
    assert!(rt.state.sheet.is_open());
    rt.frame(3.0);
    let medium = height(&rt);
    let mut state = State {
        phone: true,
        ..State::default()
    };
    let _ = state.sheet.open_at(rune_kit_core::SheetDetent::Large);
    let mut rt = Runtime::new(state, view, (393.0, 852.0), Env::new(false, 2.0));
    rt.set_safe_area([59.0, 0.0, 34.0, 0.0]);
    rt.frame(0.0);
    rt.frame(3.0);
    let large = height(&rt);
    assert!((medium - 852.0 / 2.0).abs() < 40.0, "medium {medium}");
    assert!((large - (852.0 - 59.0)).abs() < 40.0, "large {large}");
}

#[test]
fn shell_every_action_has_menu_and_key() {
    // Building the items parses every shortcut.
    assert_eq!(actions::menu_items().count(), actions::ACTIONS.len());
    let keys: std::collections::BTreeSet<&str> =
        actions::ACTIONS.iter().map(|a| a.shortcut).collect();
    assert_eq!(
        keys.len(),
        actions::ACTIONS.len(),
        "a shortcut is used twice"
    );
    for id in ["card.estimate", "board.sort"] {
        assert!(actions::ACTIONS.iter().any(|a| a.id == id), "no {id}");
    }
}

#[cfg(target_os = "macos")]
#[test]
fn tray_label_counts_photos_and_cards() {
    assert_eq!(
        crate::mac::tray_label(Counts {
            photos: 10_000,
            cards: 800
        }),
        "10,000 photos, 800 cards"
    );
}

#[test]
fn lab_args_read_both_forms_and_ignore_the_rest() {
    let args = Args::parse([
        "-psn_0_1",
        "--lab-reset",
        "--lab-goto=reader",
        "--lab-control",
        "stall",
    ])
    .expect("valid");
    assert_eq!(
        args,
        Args {
            reset: true,
            goto: Some(Screen::Reader),
            control: Some(Control::Stall)
        }
    );
    assert!(Args::parse(["--lab-goto", "map"]).is_err());
    assert!(Args::parse(["--lab-control"]).is_err());
    assert!(Args::parse(["--lab-goto=board", "--lab-goto=reader"]).is_err());
}

#[test]
fn lab_args_runner_comes_from_the_arm_file() {
    let runner = Runner::parse(include_str!("../../../arm.toml")).expect("arm.toml names a runner");
    assert_eq!(runner.program, "labdrive");
    let (_, args) = runner.command(std::path::Path::new("/h"), "c1");
    assert!(
        args.contains(&"c1".to_owned()) && args.contains(&"rune-mac".to_owned()),
        "{args:?}"
    );
}

#[test]
fn lab_args_paths_take_the_group_container_on_the_phone() {
    let group = std::path::Path::new("/g");
    let p = port::paths(std::path::Path::new("/h"), "rune-ios", None, Some(group));
    assert_eq!(p.images, std::path::Path::new("/g/Library/dataset/images"));
    assert_eq!(
        p.manifest,
        std::path::Path::new("/g/Library/dataset/manifest.json")
    );
    assert_eq!(p.data, std::path::Path::new("/h/arms/rune-ios"));
}

#[test]
fn shell_phone_stamps_write_the_four_line_shapes() {
    let dir = std::env::temp_dir().join(format!("lab-rune-stamps-{}", std::process::id()));
    let file = dir.join("lab/results.jsonl");
    let stamps = Stamps::start(file.clone(), Some(1.0)).expect("start");
    for (i, name) in ["lab.ready", "lab.presented", "lab.stall"]
        .into_iter()
        .enumerate()
    {
        stamps.append(name, i as f64 + 2.0).expect("append");
    }
    let lines = std::fs::read_to_string(&file).expect("read");
    let parsed: Vec<serde_json::Value> = lines
        .lines()
        .map(|l| serde_json::from_str(l).expect("json"))
        .collect();
    let shapes: Vec<(&str, f64)> = parsed
        .iter()
        .map(|v| {
            (
                v["signpost"].as_str().unwrap_or(""),
                v["t"].as_f64().unwrap_or(0.0),
            )
        })
        .collect();
    assert_eq!(
        shapes,
        [
            ("exec", 1.0),
            ("lab.ready", 2.0),
            ("lab.presented", 3.0),
            ("lab.stall", 4.0)
        ]
    );
    let restarted = Stamps::start(file.clone(), None).expect("restart");
    drop(restarted);
    assert_eq!(std::fs::read_to_string(&file).expect("read"), "");
    std::fs::remove_dir_all(dir).expect("clean");
}

#[test]
fn reader_says_why_the_corpus_is_missing() {
    let book = crate::reader::Book::read(std::path::Path::new("/nonexistent"));
    assert!(book.blocks.is_empty());
    let error = book.error.expect("an error the Reader shows");
    assert!(error.contains("/nonexistent"), "{error}");
}

#[test]
fn reader_cuts_fence_attributes_in_quoted_blocks_too() {
    let quoted = crate::reader::BOOK
        .blocks
        .iter()
        .find(|b| b.source.contains("> ```rust"))
        .expect("a quoted Rust listing");
    assert!(!quoted.source.contains("rust,"), "{}", quoted.source);
}

/// The Mac posts `lab.ready` for a frame the display has shown: a discarded one is asked for again on a later frame.
#[cfg(target_os = "macos")]
#[test]
fn ready_waits_for_a_shown_frame() {
    let file = std::env::temp_dir().join(format!("lab-rune-ready-{}", std::process::id()));
    let mut s = State {
        stamps: Some(Stamps::start(file.clone(), None).expect("stamps")),
        ..State::default()
    };
    let ready = || {
        std::fs::read_to_string(&file)
            .expect("stamps")
            .matches("lab.ready")
            .count()
    };
    assert!(s.ready.due(1.0));
    s.answer_ready(false);
    assert_eq!(ready(), 0);
    assert!(s.ready.due(2.0), "a discarded frame is not the last one");
    s.answer_ready(true);
    assert_eq!(ready(), 1);
    assert!(!s.ready.due(3.0));
}
