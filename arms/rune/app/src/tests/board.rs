use std::path::PathBuf;

use lab_core::{Db, board};
use rune::{ElementInfo, Env, Ime, Key, KeyEvent, Mods, Runtime, TouchPhase};

use crate::{Screen, State, board as ui, view};

/// A seeded board in its own file, so a second `Db` can read what the screen wrote.
struct File(PathBuf);

impl File {
    fn new(name: &str) -> Self {
        let path = std::env::temp_dir().join(format!("lab-rune-{name}-{}.db", std::process::id()));
        let _ = std::fs::remove_file(&path);
        let mut db = Db::open(&path).expect("temp db");
        board::seed(&mut db).expect("seed");
        Self(path)
    }

    fn open(&self) -> Db {
        Db::open(&self.0).expect("temp db")
    }

    fn title(&self, id: i64) -> String {
        board::card(&self.open(), id).expect("card").title
    }
}

impl Drop for File {
    fn drop(&mut self) {
        for suffix in ["", "-wal", "-shm"] {
            let _ = std::fs::remove_file(format!("{}{suffix}", self.0.display()));
        }
    }
}

/// Sets the mode of the database and the WAL files a read-only connection left beside it.
fn set_mode(file: &File, mode: u32) {
    use std::os::unix::fs::PermissionsExt;
    for suffix in ["", "-wal", "-shm"] {
        let path = format!("{}{suffix}", file.0.display());
        if std::path::Path::new(&path).exists() {
            std::fs::set_permissions(&path, std::fs::Permissions::from_mode(mode)).expect("mode");
        }
    }
}

fn runtime(file: &File, phone: bool) -> Runtime<State> {
    let mut state = State {
        phone,
        screen: Screen::Board,
        db: Some(file.open()),
        ..State::default()
    };
    state.load_board();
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

fn element(rt: &mut Runtime<State>, key: &str) -> ElementInfo {
    rt.elements()
        .into_iter()
        .find(|e| e.key.as_deref() == Some(key))
        .unwrap_or_else(|| panic!("no {key}"))
}

fn centre(rt: &mut Runtime<State>, key: &str) -> (f32, f32) {
    let [x, y, w, h] = element(rt, key).target;
    (x + w / 2.0, y + h / 2.0)
}

fn click(rt: &mut Runtime<State>, key: &str, t: f64) {
    let (x, y) = centre(rt, key);
    rt.pointer_down(x, y);
    rt.pointer_up(x, y);
    rt.frame(t);
}

fn drag(rt: &mut Runtime<State>, from: &str, to: &str, t: f64) {
    let (x0, y0) = centre(rt, from);
    let (x1, y1) = centre(rt, to);
    rt.pointer_down(x0, y0);
    for step in 1..=4 {
        let f = step as f32 / 4.0;
        rt.pointer_move(x0 + (x1 - x0) * f, y0 + (y1 - y0) * f);
        rt.frame(t + f64::from(step) * 0.016);
    }
    rt.pointer_up(x1, y1);
    rt.frame(t + 0.1);
}

fn key(rt: &mut Runtime<State>, key: Key, t: f64) {
    rt.key(KeyEvent {
        key,
        mods: Mods::NONE,
    });
    rt.frame(t);
}

#[test]
fn board_move_persists() {
    let file = File::new("move");
    let mut rt = runtime(&file, false);
    let id = rt.state.board.cards[0][0].id;
    drag(&mut rt, &format!("card-{id}"), "column-1", 1.0);
    let moved = board::card(&file.open(), id).expect("card");
    assert_eq!(moved.column_id, rt.state.board.columns[1].id);
}

#[test]
fn board_edit_persists() {
    let file = File::new("edit");
    let mut rt = runtime(&file, false);
    let id = rt.state.board.cards[0][0].id;
    click(&mut rt, &format!("card-{id}"), 1.0);
    key(&mut rt, Key::Enter, 1.1);
    assert_eq!(rt.state.board.editing, Some(id));
    rt.key(KeyEvent {
        key: Key::Command('a'),
        mods: Mods {
            cmd: true,
            ..Mods::NONE
        },
    });
    rt.frame(1.2);
    rt.ime(Ime::Preedit("かん".into(), None, Vec::new()));
    rt.frame(1.3);
    assert_eq!(rt.focused_preedit().map(|(text, _)| text), Some("かん"));
    rt.ime(Ime::Commit("漢".into()));
    rt.frame(1.4);
    key(&mut rt, Key::Enter, 1.5);
    assert_eq!(rt.state.board.editing, None);
    assert_eq!(file.title(id), "漢");
}

#[test]
fn board_undo_redo() {
    let file = File::new("undo");
    let mut rt = runtime(&file, true);
    let start = board::board_digest(&file.open()).expect("digest");
    let id = rt.state.board.cards[0][0].id;
    drag(&mut rt, &format!("card-{id}"), "chip-2", 1.0);
    let moved = board::board_digest(&file.open()).expect("digest");
    assert_ne!(moved, start);
    click(&mut rt, "board-undo", 2.0);
    assert_eq!(board::board_digest(&file.open()).expect("digest"), start);
    click(&mut rt, "board-redo", 3.0);
    assert_eq!(board::board_digest(&file.open()).expect("digest"), moved);
}

#[test]
fn board_palette_finds_card() {
    let file = File::new("palette");
    let mut rt = runtime(&file, false);
    let card = rt.state.board.cards[2][40].clone();
    let action = crate::actions::ACTIONS
        .iter()
        .find(|a| a.id == "board.palette")
        .expect("action");
    rt.update(|s, tx| (action.run)(s, tx));
    rt.frame(1.0);
    rt.ime(Ime::Commit(card.title.clone()));
    rt.frame(1.1);
    let found = ui::results(&rt.state);
    assert_eq!(found[0].1, card.title);
    key(&mut rt, Key::Enter, 1.2);
    assert!(!rt.state.board.palette);
    let picked = rt.state.board.selected.expect("a card");
    assert_eq!(rt.state.board.card(picked).expect("card").title, card.title);
}

#[test]
fn board_context_menu_duplicates_and_deletes() {
    let file = File::new("menu");
    let mut rt = runtime(&file, false);
    let id = rt.state.board.cards[0][0].id;
    for (item, cards, t) in [("menu-duplicate", 801, 1.0), ("menu-delete", 800, 3.0)] {
        let (x, y) = centre(&mut rt, &format!("card-{id}"));
        rt.secondary_down(x, y);
        rt.secondary_up(x, y);
        rt.frame(t);
        rt.frame(t + 0.5);
        click(&mut rt, item, t + 1.0);
        assert_eq!(
            board::count_cards(&file.open()).expect("count"),
            cards,
            "{item}"
        );
    }
}

fn touch(rt: &mut Runtime<State>, phase: TouchPhase, (x, y): (f32, f32), t: f64) {
    rt.touch(1, phase, x, y, t);
    rt.frame(t);
}

#[test]
fn board_phone_long_press_drags_to_a_chip() {
    let file = File::new("touch-drag");
    let mut rt = runtime(&file, true);
    let id = rt.state.board.cards[0][0].id;
    let from = centre(&mut rt, &format!("card-{id}"));
    let to = centre(&mut rt, "chip-1");
    touch(&mut rt, TouchPhase::Started, from, 1.0);
    rt.frame(1.7);
    touch(&mut rt, TouchPhase::Moved, to, 1.8);
    touch(&mut rt, TouchPhase::Ended, to, 1.9);
    let column = rt.state.board.columns[1].id;
    assert_eq!(
        board::card(&file.open(), id).expect("card").column_id,
        column
    );
    click(&mut rt, "chip-3", 2.0);
    for i in 1..30 {
        rt.frame(2.0 + f64::from(i) * 0.05);
    }
    assert_eq!(rt.state.board.page, 1);
    assert!(element(&mut rt, "column-2").rect[0].abs() < 1.0);
}

#[test]
fn board_phone_long_press_in_place_opens_the_menu() {
    let file = File::new("touch-menu");
    let mut rt = runtime(&file, true);
    let id = rt.state.board.cards[0][0].id;
    let at = centre(&mut rt, &format!("card-{id}"));
    touch(&mut rt, TouchPhase::Started, at, 1.0);
    rt.frame(1.7);
    touch(&mut rt, TouchPhase::Ended, at, 1.8);
    assert_eq!(rt.state.board.menu.map(|(card, _)| card), Some(id));
}

#[test]
fn board_phone_tap_on_the_selected_card_edits_and_cmd_k_searches() {
    let file = File::new("phone-keys");
    let mut rt = runtime(&file, true);
    let id = rt.state.board.cards[0][0].id;
    click(&mut rt, &format!("card-{id}"), 1.0);
    click(&mut rt, &format!("card-{id}"), 2.0);
    assert_eq!(rt.state.board.editing, Some(id));
    rt.key(KeyEvent {
        key: Key::Command('k'),
        mods: Mods {
            cmd: true,
            ..Mods::NONE
        },
    });
    rt.frame(3.0);
    assert!(rt.state.board.sheet.is_open());
}

#[test]
fn board_a_card_sits_in_a_labelled_column() {
    let file = File::new("a11y");
    let mut rt = runtime(&file, false);
    assert_eq!(
        element(&mut rt, "column-0").label.as_deref(),
        Some("Backlog")
    );
}

#[test]
fn board_text_field_chords_reach_the_field_first() {
    for item in crate::actions::menu_items() {
        let id = item.item_id().to_owned();
        let field_chord = id.starts_with("card.")
            || id == "board.undo"
            || id == "board.redo"
            || id == "photos.previous"
            || id == "photos.next";
        assert_eq!(item.is_keys_first(), field_chord, "{id}");
    }
}

#[test]
fn board_nudge_past_an_edge_column_changes_nothing() {
    let file = File::new("nudge");
    let mut rt = runtime(&file, false);
    let start = board::board_digest(&file.open()).expect("digest");
    for (column, step) in [(0, -1), (3, 1)] {
        let id = rt.state.board.cards[column][5].id;
        rt.update(|s, tx| {
            s.select_card(id, tx);
            s.nudge(step, 0, tx);
        });
        assert_eq!(
            board::board_digest(&file.open()).expect("digest"),
            start,
            "column {column}"
        );
    }
}

#[test]
fn board_score_matches_word_by_word() {
    assert!(ui::score("rev grid", "Review native grid").is_some());
    assert!(ui::score("xyz", "Review native grid").is_none());
    assert!(ui::score("grid", "Trim grid") > ui::score("grid", "Trim the gradient id"));
}

#[test]
fn board_change_reloads_the_card_count_the_state_holds() {
    let file = File::new("count");
    let mut state = State {
        db: Some(file.open()),
        ..State::default()
    };
    state.load_board();
    let before = state.counts.cards;
    let id = state.board.cards[0][0].id;
    board::duplicate_card(state.db.as_mut().expect("db"), id).expect("duplicate");
    state.load_board();
    assert_eq!(state.counts.cards, before + 1);
}

fn shown_error(rt: &mut Runtime<State>) -> Option<String> {
    rt.elements()
        .into_iter()
        .find(|e| e.key.as_deref() == Some("board-error"))
        .and_then(|e| e.text)
}

/// A card's title typed over its editor, committed with Enter.
fn retitle(rt: &mut Runtime<State>, title: &str, t: f64) {
    rt.key(KeyEvent {
        key: Key::Command('a'),
        mods: Mods {
            cmd: true,
            ..Mods::NONE
        },
    });
    rt.frame(t + 0.1);
    rt.ime(Ime::Commit(title.into()));
    rt.frame(t + 0.2);
    key(rt, Key::Enter, t + 0.3);
}

/// A database the OS will not let the core write to: a refused change says so on the Board, undo with no history keeps
/// that message, and the next change that saves clears it.
#[test]
fn board_failed_write_leaves_a_message() {
    let file = File::new("readonly");
    set_mode(&file, 0o444);
    let mut rt = runtime(&file, true);
    let id = rt.state.board.cards[0][0].id;
    let before = file.title(id);
    click(&mut rt, &format!("card-{id}"), 1.0);
    click(&mut rt, &format!("card-{id}"), 2.0);
    assert_eq!(rt.state.board.editing, Some(id));
    retitle(&mut rt, "Renamed", 3.0);
    assert_eq!(rt.state.board.editing, None);
    assert_eq!(file.title(id), before);
    let message = shown_error(&mut rt).expect("a message");
    assert!(
        message.starts_with("The Board could not save the change: "),
        "{message}"
    );

    click(&mut rt, "board-undo", 4.0);
    assert_eq!(shown_error(&mut rt), Some(message));

    set_mode(&file, 0o644);
    rt.state.db = Some(file.open());
    click(&mut rt, &format!("card-{id}"), 5.0);
    assert_eq!(rt.state.board.editing, Some(id));
    retitle(&mut rt, "Saved", 6.0);
    assert_eq!(file.title(id), "Saved");
    assert_eq!(shown_error(&mut rt), None);
}

/// A move onto its own place saves nothing, so a refused write's message must stay.
#[test]
fn board_no_op_move_keeps_a_refused_write_message() {
    let file = File::new("readonly-move");
    set_mode(&file, 0o444);
    let mut rt = runtime(&file, false);
    let id = rt.state.board.cards[0][0].id;
    click(&mut rt, &format!("card-{id}"), 1.0);
    key(&mut rt, Key::Enter, 1.1);
    retitle(&mut rt, "Renamed", 1.2);
    let message = shown_error(&mut rt).expect("a message");
    // The top card dropped on the top edge of the card below it: its own slot.
    let top = rt.state.board.cards[0][0].id;
    let below = rt.state.board.cards[0][1].id;
    let [bx, by, bw, _] = element(&mut rt, &format!("card-{below}")).target;
    let (x0, y0) = centre(&mut rt, &format!("card-{top}"));
    let (x1, y1) = (bx + bw / 2.0, by + 1.0);
    rt.pointer_down(x0, y0);
    for step in 1..=4 {
        let f = step as f32 / 4.0;
        rt.pointer_move(x0 + (x1 - x0) * f, y0 + (y1 - y0) * f);
        rt.frame(2.0 + f64::from(step) * 0.016);
    }
    rt.pointer_up(x1, y1);
    rt.frame(2.1);
    assert_eq!(rt.state.board.cards[0][0].id, top);
    assert_eq!(shown_error(&mut rt), Some(message));
}

/// A click, and the frames a menu needs to mount.
fn press(rt: &mut Runtime<State>, key: &str, t: f64) {
    click(rt, key, t);
    rt.frame(t + 0.5);
}

/// Replaces the badge's number by typing and saves with Return.
fn estimate(rt: &mut Runtime<State>, id: i64, typed: &str, t: f64) {
    press(rt, &format!("estimate-{id}"), t);
    let cmd = Mods {
        cmd: true,
        ..Mods::NONE
    };
    rt.key(KeyEvent {
        key: Key::Command('a'),
        mods: cmd,
    });
    rt.frame(t + 0.6);
    rt.ime(Ime::Commit(typed.into()));
    rt.frame(t + 0.7);
    key(rt, Key::Enter, t + 0.8);
}

fn stored(file: &File, id: i64) -> Option<u8> {
    board::card_estimate(&file.open(), id).expect("card")
}

#[test]
fn estimate_badge_edit_sort() {
    let file = File::new("estimate");
    let mut rt = runtime(&file, false);

    let ids: Vec<i64> = rt.state.board.cards[0].iter().map(|c| c.id).collect();
    let badge = format!("estimate-{}", ids[0]);
    assert_eq!(
        element(&mut rt, &badge).label.as_deref(),
        Some("No estimate")
    );

    estimate(&mut rt, ids[1], "5", 1.0);
    estimate(&mut rt, ids[2], "99", 3.0);
    estimate(&mut rt, ids[3], "5", 5.0);
    estimate(&mut rt, ids[0], "x", 7.0);
    assert_eq!(rt.state.board.editing, None);
    assert_eq!(
        [ids[0], ids[1], ids[2], ids[3]].map(|id| stored(&file, id)),
        [None, Some(5), Some(13), Some(5)]
    );
    let badge = format!("estimate-{}", ids[2]);
    assert_eq!(
        element(&mut rt, &badge).label.as_deref(),
        Some("Estimate 13")
    );

    let shown = |rt: &Runtime<State>| -> Vec<i64> {
        rt.state.board.cards[0].iter().map(|c| c.id).collect()
    };
    press(&mut rt, "column-menu-0-trigger", 9.0);
    press(&mut rt, "menu-sort-estimate", 10.0);
    // Highest first; the two fives and the unestimated keep the core's order.
    assert_eq!(shown(&rt)[..5], [ids[2], ids[1], ids[3], ids[0], ids[4]]);

    press(&mut rt, "column-menu-0-trigger", 11.0);
    press(&mut rt, "menu-sort-estimate", 12.0);
    assert_eq!(shown(&rt), ids);
}

#[test]
fn estimate_controls_are_big_enough_to_hit() {
    let file = File::new("estimate-hit");
    for (phone, least) in [(false, 24.0), (true, 44.0)] {
        let mut rt = runtime(&file, phone);
        let id = rt.state.board.cards[0][0].id;
        let [_, _, w, h] = element(&mut rt, &format!("estimate-{id}")).target;
        assert!(w >= least && h >= least, "badge: {w} x {h}");
        // The menu's trigger wrapper keeps the header's height; the button inside it reaches past it.
        let [x, y, w, h] = rt
            .elements()
            .into_iter()
            .find(|e| e.label.as_deref() == Some("Backlog column menu"))
            .expect("menu button")
            .target;
        assert!(w >= least && h >= least, "menu button: {w} x {h}");
        rt.pointer_down(x + w / 2.0, y + 1.0);
        rt.pointer_up(x + w / 2.0, y + 1.0);
        rt.frame(1.0);
        assert_eq!(
            rt.state.board.column_menu,
            Some(0),
            "a press at its top edge"
        );
    }
}
