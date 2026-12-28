//! Tests of `actions`.

use super::*;

#[test]
fn the_table_holds_the_actions_of_the_row() {
    let ids: Vec<&str> = table().actions.iter().map(|a| a.id.as_str()).collect();
    assert_eq!(
        ids,
        [
            "screen.photos",
            "screen.board",
            "screen.reader",
            "screen.theme",
            "theme.scheme",
            "theme.contrast",
            "theme.accent.next",
            "theme.density",
            "theme.glass",
            "app.palette",
            "edit.undo",
            "edit.redo",
            "board.rename",
            "board.duplicate",
            "board.delete",
            "board.move-up",
            "board.move-down",
            "board.move-left",
            "board.move-right",
            "board.sort-estimate",
            RUN_MEASUREMENT,
            QUIT,
            "photos.next",
            "photos.prev",
            "photos.zoom",
            "photos.select-all",
            "photos.info",
            "reader.find"
        ]
    );
}

#[test]
fn ids_are_unique_and_every_action_has_a_known_menu() {
    let t = table();
    for (i, a) in t.actions.iter().enumerate() {
        assert!(
            t.actions[i + 1..].iter().all(|b| b.id != a.id),
            "{} twice",
            a.id
        );
        assert!(
            t.menus.contains(&a.menu),
            "{} names the unknown menu {}",
            a.id,
            a.menu
        );
    }
}

/// The one action with no menu accelerator: the page binds its Cmd-A (`commands.tsx`) and runs it at the keydown, not a
/// menu round trip later.
const PAGE_KEY: &str = "photos.select-all";

#[test]
fn every_menu_action_has_a_key_equivalent_and_no_two_share_one() {
    let keys: Vec<&str> = table()
        .actions
        .iter()
        .filter(|a| a.id != PAGE_KEY)
        .map(|a| {
            a.accelerator
                .as_deref()
                .unwrap_or_else(|| panic!("{} has no accelerator (SH4)", a.id))
        })
        .collect();
    for (i, key) in keys.iter().enumerate() {
        assert!(!keys[i + 1..].contains(key), "{key} is bound twice");
    }
}

#[test]
fn select_all_has_no_menu_accelerator() {
    let select_all = table()
        .actions
        .iter()
        .find(|a| a.id == PAGE_KEY)
        .expect("photos.select-all is in the table");
    assert_eq!(select_all.accelerator, None);
}

#[test]
fn the_screens_take_cmd_1_to_4_and_the_theme_actions_their_chords() {
    let key = |id: &str| {
        table()
            .actions
            .iter()
            .find(|a| a.id == id)
            .and_then(|a| a.accelerator.clone())
    };
    assert_eq!(key("screen.photos").as_deref(), Some("CmdOrCtrl+1"));
    assert_eq!(key("screen.board").as_deref(), Some("CmdOrCtrl+2"));
    assert_eq!(key("screen.reader").as_deref(), Some("CmdOrCtrl+3"));
    assert_eq!(key("screen.theme").as_deref(), Some("CmdOrCtrl+4"));
    assert_eq!(key("theme.scheme").as_deref(), Some("CmdOrCtrl+Shift+L"));
    assert_eq!(key("theme.contrast").as_deref(), Some("CmdOrCtrl+Shift+K"));
    assert_eq!(
        key("theme.accent.next").as_deref(),
        Some("CmdOrCtrl+Shift+A")
    );
    assert_eq!(key("theme.density").as_deref(), Some("CmdOrCtrl+Shift+D"));
}
