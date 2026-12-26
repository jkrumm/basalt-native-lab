//! SH4: the one table of the Mac actions. The menu bar is built from it, so every action has a menu item and a
//! shortcut; screen rows add their rows here.

use rune::{MenuItem, Shortcut, Tx};

use crate::{Screen, State};

pub struct Action {
    pub id: &'static str,
    pub title: &'static str,
    pub menu: &'static str,
    pub shortcut: &'static str,
    pub run: fn(&mut State, &mut Tx),
    /// Set on a card action: the context menu, menu bar, palette, search sheet and shortcuts all read it from here.
    pub card: Option<CardAction>,
}

/// What a card action does to a card, and when it is offered.
pub struct CardAction {
    /// The key of its context menu item.
    pub key: &'static str,
    /// Allowed on this card. [`State::board_keys`] gates every surface that has no card of its own.
    pub allowed: fn(&State, i64) -> bool,
    pub apply: fn(&mut State, i64, &mut Tx),
}

impl Action {
    /// Offered and runnable now, from the menu bar, the palette, the search sheet or a shortcut.
    pub fn enabled(&self, s: &State) -> bool {
        match &self.card {
            None => true,
            Some(card) => {
                s.board_keys() && s.board.selected.is_some_and(|id| (card.allowed)(s, id))
            }
        }
    }
}

/// The action of that id.
pub fn find(id: &str) -> Option<&'static Action> {
    ACTIONS.iter().find(|a| a.id == id)
}

/// The card actions in the order of the context menu.
pub fn card_actions() -> impl Iterator<Item = (&'static Action, &'static CardAction)> {
    ACTIONS
        .iter()
        .filter_map(|a| a.card.as_ref().map(|c| (a, c)))
}

fn always(_: &State, _: i64) -> bool {
    true
}

/// The card is in another column than `C`.
fn not_in<const C: usize>(s: &State, id: i64) -> bool {
    s.board.locate(id).is_some_and(|(c, _)| c != C)
}

fn move_to<const C: usize>(s: &mut State, id: i64, tx: &mut Tx) {
    s.move_to_end(id, C, tx);
}

fn can_up(s: &State, id: i64) -> bool {
    s.board.locate(id).is_some_and(|(_, r)| r > 0)
}

fn can_down(s: &State, id: i64) -> bool {
    s.board
        .locate(id)
        .is_some_and(|(c, r)| r + 1 < s.board.cards[c].len())
}

fn can_left(s: &State, id: i64) -> bool {
    s.board.locate(id).is_some_and(|(c, _)| c > 0)
}

fn can_right(s: &State, id: i64) -> bool {
    s.board
        .locate(id)
        .is_some_and(|(c, _)| c + 1 < s.board.cards.len())
}

fn step(s: &mut State, id: i64, columns: isize, rows: isize, tx: &mut Tx) {
    s.board.selected = Some(id);
    s.nudge(columns, rows, tx);
}

pub const ACTIONS: &[Action] = &[
    Action {
        id: "screen.photos",
        title: "Photos",
        menu: "Go",
        shortcut: "cmd+1",
        run: |s, tx| s.navigate(Screen::Photos, tx),
        card: None,
    },
    Action {
        id: "screen.board",
        title: "Board",
        menu: "Go",
        shortcut: "cmd+2",
        run: |s, tx| s.navigate(Screen::Board, tx),
        card: None,
    },
    Action {
        id: "screen.reader",
        title: "Reader",
        menu: "Go",
        shortcut: "cmd+3",
        run: |s, tx| s.navigate(Screen::Reader, tx),
        card: None,
    },
    Action {
        id: "screen.theme",
        title: "Theme",
        menu: "Go",
        shortcut: "cmd+4",
        run: |s, tx| s.navigate(Screen::Theme, tx),
        card: None,
    },
    Action {
        id: "screen.due",
        title: "Due",
        menu: "Go",
        shortcut: "cmd+5",
        run: |s, tx| s.navigate(Screen::Due, tx),
        card: None,
    },
    Action {
        id: "photos.previous",
        title: "Previous Photo",
        menu: "Photo",
        shortcut: "cmd+left",
        run: |s, tx| s.step_photo(-1, tx),
        card: None,
    },
    Action {
        id: "photos.next",
        title: "Next Photo",
        menu: "Photo",
        shortcut: "cmd+right",
        run: |s, tx| s.step_photo(1, tx),
        card: None,
    },
    Action {
        id: "photos.open",
        title: "Open Photo",
        menu: "Photo",
        shortcut: "cmd+o",
        run: |s, tx| {
            if s.screen == Screen::Photos {
                s.open_photo(s.photos.current, tx);
            }
        },
        card: None,
    },
    Action {
        id: "photos.back",
        title: "Back to Grid",
        menu: "Photo",
        shortcut: "cmd+[",
        run: |s, tx| s.close_viewer(tx),
        card: None,
    },
    Action {
        id: "photos.actual-size",
        title: "Actual Size",
        menu: "Photo",
        shortcut: "cmd+0",
        run: |s, tx| s.actual_size(tx),
        card: None,
    },
    Action {
        id: "photos.info",
        title: "Photo Info",
        menu: "Photo",
        shortcut: "cmd+i",
        run: |s, tx| s.toggle_info(tx),
        card: None,
    },
    Action {
        id: "find",
        title: "Find",
        menu: "Edit",
        shortcut: "cmd+f",
        run: |s, tx| match s.screen {
            Screen::Reader => s.open_find(tx),
            _ => s.focus_search(tx),
        },
        card: None,
    },
    Action {
        id: "find.next",
        title: "Find Next",
        menu: "Edit",
        shortcut: "cmd+g",
        run: |s, tx| s.step_match(true, tx),
        card: None,
    },
    Action {
        id: "find.previous",
        title: "Find Previous",
        menu: "Edit",
        shortcut: "cmd+shift+g",
        run: |s, tx| s.step_match(false, tx),
        card: None,
    },
    Action {
        id: "reader.contents",
        title: "Table of Contents",
        menu: "View",
        shortcut: "cmd+shift+t",
        run: |s, tx| s.toggle_contents(tx),
        card: None,
    },
    Action {
        id: "board.palette",
        title: "Search Cards and Commands",
        menu: "Board",
        shortcut: "cmd+k",
        run: |s, tx| s.open_search(tx),
        card: None,
    },
    Action {
        id: "board.undo",
        title: "Undo",
        menu: "Edit",
        shortcut: "cmd+z",
        run: |s, tx| s.undo(tx),
        card: None,
    },
    Action {
        id: "board.redo",
        title: "Redo",
        menu: "Edit",
        shortcut: "cmd+shift+z",
        run: |s, tx| s.redo(tx),
        card: None,
    },
    Action {
        id: "card.edit",
        title: "Edit Card Title",
        menu: "Board",
        // Return alone does it too (board.rs); as a menu key it would take Return from every field.
        shortcut: "cmd+enter",
        run: |s, tx| s.perform("card.edit", tx),
        card: Some(CardAction {
            key: "menu-edit",
            allowed: always,
            apply: State::begin_edit,
        }),
    },
    Action {
        id: "card.estimate",
        title: "Edit Estimate",
        menu: "Board",
        shortcut: "cmd+e",
        run: |s, tx| s.perform("card.estimate", tx),
        card: Some(CardAction {
            key: "menu-estimate",
            allowed: always,
            apply: State::begin_estimate,
        }),
    },
    Action {
        id: "card.due",
        title: "Set Due Date…",
        menu: "Board",
        shortcut: "cmd+shift+u",
        run: |s, tx| s.perform("card.due", tx),
        card: Some(CardAction {
            key: "menu-due",
            allowed: always,
            apply: State::open_due,
        }),
    },
    Action {
        id: "card.to-backlog",
        title: "Move to Backlog",
        menu: "Board",
        shortcut: "cmd+ctrl+1",
        run: |s, tx| s.perform("card.to-backlog", tx),
        card: Some(CardAction {
            key: "menu-move-0",
            allowed: not_in::<0>,
            apply: move_to::<0>,
        }),
    },
    Action {
        id: "card.to-todo",
        title: "Move to Todo",
        menu: "Board",
        shortcut: "cmd+ctrl+2",
        run: |s, tx| s.perform("card.to-todo", tx),
        card: Some(CardAction {
            key: "menu-move-1",
            allowed: not_in::<1>,
            apply: move_to::<1>,
        }),
    },
    Action {
        id: "card.to-doing",
        title: "Move to Doing",
        menu: "Board",
        shortcut: "cmd+ctrl+3",
        run: |s, tx| s.perform("card.to-doing", tx),
        card: Some(CardAction {
            key: "menu-move-2",
            allowed: not_in::<2>,
            apply: move_to::<2>,
        }),
    },
    Action {
        id: "card.to-done",
        title: "Move to Done",
        menu: "Board",
        shortcut: "cmd+ctrl+4",
        run: |s, tx| s.perform("card.to-done", tx),
        card: Some(CardAction {
            key: "menu-move-3",
            allowed: not_in::<3>,
            apply: move_to::<3>,
        }),
    },
    Action {
        id: "card.up",
        title: "Move Card Up",
        menu: "Board",
        shortcut: "cmd+alt+up",
        run: |s, tx| s.perform("card.up", tx),
        card: Some(CardAction {
            key: "menu-up",
            allowed: can_up,
            apply: |s, id, tx| step(s, id, 0, -1, tx),
        }),
    },
    Action {
        id: "card.down",
        title: "Move Card Down",
        menu: "Board",
        shortcut: "cmd+alt+down",
        run: |s, tx| s.perform("card.down", tx),
        card: Some(CardAction {
            key: "menu-down",
            allowed: can_down,
            apply: |s, id, tx| step(s, id, 0, 1, tx),
        }),
    },
    Action {
        id: "card.left",
        title: "Move Card Left",
        menu: "Board",
        shortcut: "cmd+alt+left",
        run: |s, tx| s.perform("card.left", tx),
        card: Some(CardAction {
            key: "menu-left",
            allowed: can_left,
            apply: |s, id, tx| step(s, id, -1, 0, tx),
        }),
    },
    Action {
        id: "card.right",
        title: "Move Card Right",
        menu: "Board",
        shortcut: "cmd+alt+right",
        run: |s, tx| s.perform("card.right", tx),
        card: Some(CardAction {
            key: "menu-right",
            allowed: can_right,
            apply: |s, id, tx| step(s, id, 1, 0, tx),
        }),
    },
    Action {
        id: "board.sort",
        title: "Sort by Estimate",
        menu: "Board",
        shortcut: "cmd+alt+s",
        run: |s, tx| s.perform("board.sort", tx),
        card: Some(CardAction {
            key: "menu-sort",
            allowed: always,
            apply: State::sort_column_of,
        }),
    },
    Action {
        id: "card.duplicate",
        title: "Duplicate Card",
        menu: "Board",
        shortcut: "cmd+d",
        run: |s, tx| s.perform("card.duplicate", tx),
        card: Some(CardAction {
            key: "menu-duplicate",
            allowed: always,
            apply: State::duplicate,
        }),
    },
    Action {
        id: "card.delete",
        title: "Delete Card",
        menu: "Board",
        shortcut: "cmd+backspace",
        run: |s, tx| s.perform("card.delete", tx),
        card: Some(CardAction {
            key: "menu-delete",
            allowed: always,
            apply: State::delete,
        }),
    },
    Action {
        id: "theme.scheme",
        title: "Cycle Color Scheme",
        menu: "View",
        shortcut: "cmd+shift+l",
        run: |s, tx| s.cycle_scheme(tx),
        card: None,
    },
    Action {
        id: "theme.contrast",
        title: "Cycle Contrast",
        menu: "View",
        shortcut: "cmd+shift+c",
        run: |s, tx| s.cycle_contrast(tx),
        card: None,
    },
    Action {
        id: "theme.accent",
        title: "Next Accent",
        menu: "View",
        shortcut: "cmd+shift+a",
        run: |s, tx| s.next_accent(tx),
        card: None,
    },
    Action {
        id: "theme.glass",
        title: "Toggle Glass",
        menu: "View",
        shortcut: "cmd+shift+m",
        run: |s, tx| s.toggle_glass(tx),
        card: None,
    },
    Action {
        id: "theme.density",
        title: "Toggle Density",
        menu: "View",
        shortcut: "cmd+shift+d",
        run: |s, tx| s.toggle_density(tx),
        card: None,
    },
    Action {
        id: "lab.run-measurement",
        title: "Run Measurement",
        menu: "Lab",
        shortcut: "cmd+shift+r",
        run: |s, _| s.run_measurement(),
        card: None,
    },
];

/// The native menu items of the table.
pub fn menu_items() -> impl Iterator<Item = MenuItem<State>> {
    ACTIONS.iter().map(menu_item)
}

/// The items as the menu bar shows them now: an action that is not allowed is off.
pub fn menu_items_for(s: &State) -> impl Iterator<Item = MenuItem<State>> {
    let enabled: Vec<bool> = ACTIONS.iter().map(|a| a.enabled(s)).collect();
    ACTIONS
        .iter()
        .zip(enabled)
        .map(|(a, on)| menu_item(a).enabled(on))
}

fn menu_item(a: &Action) -> MenuItem<State> {
    let shortcut: Shortcut = a
        .shortcut
        .parse()
        .expect("every shortcut of the table parses, a test checks it");
    let item = MenuItem::new(a.title, a.run)
        .id(a.id)
        .menu(a.menu)
        .key_equivalent(shortcut);
    // AppKit gives a menu chord to the menu before any view: these are a text field's own undo and line
    // editing, so a focused field takes them first.
    if a.id.starts_with("card.")
        || a.id == "photos.previous"
        || a.id == "photos.next"
        || a.id == "board.undo"
        || a.id == "board.redo"
    {
        item.keys_first()
    } else {
        item
    }
}
