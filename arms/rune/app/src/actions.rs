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
        id: "find",
        title: "Find",
        menu: "Edit",
        shortcut: "cmd+f",
        run: |s, tx| s.focus_search(tx),
    },
    Action {
        id: "theme.scheme",
        title: "Cycle Color Scheme",
        menu: "View",
        shortcut: "cmd+shift+l",
        run: |s, tx| s.cycle_scheme(tx),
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
        MenuItem::new(a.title, a.run)
            .id(a.id)
            .menu(a.menu)
            .key_equivalent(shortcut)
    })
}
