//! Tests of `menu`.

use super::*;
use crate::actions;

#[test]
fn the_menu_items_are_exactly_the_actions_of_the_table() {
    let table = actions::table();
    let plan = plan(table);
    let mut menu_ids = ids(&plan);
    let mut action_ids: Vec<&str> = table.actions.iter().map(|a| a.id.as_str()).collect();
    assert_eq!(menu_ids.len(), action_ids.len());
    menu_ids.sort_unstable();
    action_ids.sort_unstable();
    assert_eq!(menu_ids, action_ids);
}

#[test]
fn the_menus_follow_the_table_order_and_hold_their_actions() {
    let table = actions::table();
    let plan = plan(table);
    let names: Vec<&str> = plan.iter().map(|g| g.menu).collect();
    assert_eq!(
        names,
        [
            "App", "Edit", "Go", "View", "Photos", "Reader", "Board", "Lab"
        ]
    );
    let go: Vec<&str> = plan[2].actions.iter().map(|a| a.id.as_str()).collect();
    assert_eq!(
        go,
        [
            "screen.photos",
            "screen.board",
            "screen.reader",
            "screen.theme",
            "screen.due"
        ]
    );
    assert_eq!(
        plan[0]
            .actions
            .iter()
            .map(|a| a.id.as_str())
            .collect::<Vec<_>>(),
        [actions::QUIT]
    );
}

#[test]
fn an_action_in_no_listed_menu_would_be_dropped_so_the_table_test_forbids_it() {
    let bad = actions::parse(
            r#"{"menus":["Go"],"actions":[{"id":"a","label":"A","menu":"Go"},{"id":"b","label":"B","menu":"Nowhere"}]}"#,
        )
        .unwrap();
    assert_eq!(ids(&plan(&bad)), ["a"]);
}

#[test]
fn every_card_action_is_in_the_board_menu_with_a_key() {
    let table = actions::table();
    let board = plan(table)
        .into_iter()
        .find(|g| g.menu == "Board")
        .map(|g| g.actions)
        .unwrap_or_default();
    for id in [
        "board.rename",
        "board.duplicate",
        "board.delete",
        "board.move-up",
        "board.move-down",
        "board.move-left",
        "board.move-right",
        "board.sort-estimate",
        "board.set-estimate",
        "board.set-due",
    ] {
        assert!(
            board.iter().any(|a| a.id == id && a.accelerator.is_some()),
            "{id} is not in the Board menu with a key"
        );
    }
}
