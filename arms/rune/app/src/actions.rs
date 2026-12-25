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
}

pub const ACTIONS: &[Action] = &[
    Action {
        id: "screen.photos",
        title: "Photos",
        menu: "Go",
        shortcut: "cmd+1",
        run: |s, tx| s.navigate(Screen::Photos, tx),
    },
    Action {
        id: "screen.board",
        title: "Board",
        menu: "Go",
        shortcut: "cmd+2",
        run: |s, tx| s.navigate(Screen::Board, tx),
    },
    Action {
        id: "screen.reader",
        title: "Reader",
        menu: "Go",
        shortcut: "cmd+3",
        run: |s, tx| s.navigate(Screen::Reader, tx),
    },
    Action {
        id: "screen.theme",
        title: "Theme",
        menu: "Go",
        shortcut: "cmd+4",
        run: |s, tx| s.navigate(Screen::Theme, tx),
    },
    Action {
        id: "photos.previous",
        title: "Previous Photo",
        menu: "Photo",
        shortcut: "cmd+left",
        run: |s, tx| s.step_photo(-1, tx),
    },
    Action {
        id: "photos.next",
        title: "Next Photo",
        menu: "Photo",
        shortcut: "cmd+right",
        run: |s, tx| s.step_photo(1, tx),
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
    },
    Action {
        id: "photos.back",
        title: "Back to Grid",
        menu: "Photo",
        shortcut: "cmd+[",
        run: |s, tx| s.close_viewer(tx),
    },
    Action {
        id: "photos.actual-size",
        title: "Actual Size",
        menu: "Photo",
        shortcut: "cmd+0",
        run: |s, tx| s.actual_size(tx),
    },
    Action {
        id: "photos.info",
        title: "Photo Info",
        menu: "Photo",
        shortcut: "cmd+i",
        run: |s, tx| s.toggle_info(tx),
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
    },
    Action {
        id: "find.next",
        title: "Find Next",
        menu: "Edit",
        shortcut: "cmd+g",
        run: |s, tx| s.step_match(true, tx),
    },
    Action {
        id: "find.previous",
        title: "Find Previous",
        menu: "Edit",
        shortcut: "cmd+shift+g",
        run: |s, tx| s.step_match(false, tx),
    },
    Action {
        id: "reader.contents",
        title: "Table of Contents",
        menu: "View",
        shortcut: "cmd+shift+t",
        run: |s, tx| s.toggle_contents(tx),
    },
    Action {
        id: "board.palette",
        title: "Search Cards and Commands",
        menu: "Board",
        shortcut: "cmd+k",
        run: |s, tx| s.open_search(tx),
    },
    Action {
        id: "board.undo",
        title: "Undo",
        menu: "Edit",
        shortcut: "cmd+z",
        run: |s, tx| s.undo(tx),
    },
    Action {
        id: "board.redo",
        title: "Redo",
        menu: "Edit",
        shortcut: "cmd+shift+z",
        run: |s, tx| s.redo(tx),
    },
    Action {
        id: "card.edit",
        title: "Edit Card Title",
        menu: "Board",
        // Return alone does it too (board.rs); as a menu key it would take Return from every field.
        shortcut: "cmd+enter",
        run: |s, tx| s.edit_selected(tx),
    },
    Action {
        id: "card.estimate",
        title: "Edit Estimate",
        menu: "Board",
        shortcut: "cmd+e",
        run: |s, tx| s.estimate_selected(tx),
    },
    Action {
        id: "board.sort",
        title: "Sort by Estimate",
        menu: "Board",
        shortcut: "cmd+alt+s",
        run: |s, tx| s.sort_selected(tx),
    },
    Action {
        id: "card.duplicate",
        title: "Duplicate Card",
        menu: "Board",
        shortcut: "cmd+d",
        run: |s, tx| s.duplicate_selected(tx),
    },
    Action {
        id: "card.delete",
        title: "Delete Card",
        menu: "Board",
        shortcut: "cmd+backspace",
        run: |s, tx| s.delete_selected(tx),
    },
    Action {
        id: "card.up",
        title: "Move Card Up",
        menu: "Board",
        shortcut: "cmd+alt+up",
        run: |s, tx| s.nudge(0, -1, tx),
    },
    Action {
        id: "card.down",
        title: "Move Card Down",
        menu: "Board",
        shortcut: "cmd+alt+down",
        run: |s, tx| s.nudge(0, 1, tx),
    },
    Action {
        id: "card.left",
        title: "Move Card Left",
        menu: "Board",
        shortcut: "cmd+alt+left",
        run: |s, tx| s.nudge(-1, 0, tx),
    },
    Action {
        id: "card.right",
        title: "Move Card Right",
        menu: "Board",
        shortcut: "cmd+alt+right",
        run: |s, tx| s.nudge(1, 0, tx),
    },
    Action {
        id: "theme.scheme",
        title: "Cycle Color Scheme",
        menu: "View",
        shortcut: "cmd+shift+l",
        run: |s, tx| s.cycle_scheme(tx),
    },
    Action {
        id: "theme.contrast",
        title: "Cycle Contrast",
        menu: "View",
        shortcut: "cmd+shift+c",
        run: |s, tx| s.cycle_contrast(tx),
    },
    Action {
        id: "theme.accent",
        title: "Next Accent",
        menu: "View",
        shortcut: "cmd+shift+a",
        run: |s, tx| s.next_accent(tx),
    },
    Action {
        id: "theme.glass",
        title: "Toggle Glass",
        menu: "View",
        shortcut: "cmd+shift+m",
        run: |s, tx| s.toggle_glass(tx),
    },
    Action {
        id: "theme.density",
        title: "Toggle Density",
        menu: "View",
        shortcut: "cmd+shift+d",
        run: |s, tx| s.toggle_density(tx),
    },
    Action {
        id: "lab.run-measurement",
        title: "Run Measurement",
        menu: "Lab",
        shortcut: "cmd+shift+r",
        run: |s, _| s.run_measurement(),
    },
];

/// The native menu items of the table.
pub fn menu_items() -> impl Iterator<Item = MenuItem<State>> {
    ACTIONS.iter().map(|a| {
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
    })
}
