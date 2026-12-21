//! The action table (`arms/tauri/actions.json`): the one list the menu bar is built from and the frontend registers
//! its commands from (SPEC SH4). The file is compiled in, so the binary and the page cannot disagree on an id.

use std::sync::OnceLock;

use serde::Deserialize;

/// The id the menu and the page share for "quit".
pub const QUIT: &str = "app.quit";
/// The id of Lab > Run measurement.
pub const RUN_MEASUREMENT: &str = "lab.run-measurement";
/// The event the shell emits to the page for an action the page runs.
pub const EVENT: &str = "lab-action";

/// One action: a menu item, a palette command, a shortcut.
#[derive(Debug, Clone, PartialEq, Eq, Deserialize)]
pub struct Action {
    /// The id the menu item and the page's command share.
    pub id: String,
    /// The menu item's title.
    pub label: String,
    /// The menu it sits in; one of [`Table::menus`].
    pub menu: String,
    /// The key equivalent in muda's grammar, if the action has one.
    #[serde(default)]
    pub accelerator: Option<String>,
}

/// The whole table.
#[derive(Debug, Clone, Deserialize)]
pub struct Table {
    /// The menus of the menu bar that hold actions, in order.
    pub menus: Vec<String>,
    /// Every action.
    pub actions: Vec<Action>,
}

/// The text of `actions.json`.
pub const SOURCE: &str = include_str!("../../actions.json");

/// The parsed table.
pub fn table() -> &'static Table {
    static TABLE: OnceLock<Table> = OnceLock::new();
    TABLE.get_or_init(|| {
        parse(SOURCE).unwrap_or_else(|e| panic!("actions.json does not parse: {e}"))
    })
}

/// Parses an action table.
pub fn parse(source: &str) -> Result<Table, serde_json::Error> {
    serde_json::from_str(source)
}

#[cfg(test)]
mod tests {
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
                "scheme.toggle",
                RUN_MEASUREMENT,
                QUIT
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

    #[test]
    fn the_screens_take_cmd_1_to_4_and_the_scheme_toggle_cmd_shift_l() {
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
        assert_eq!(key("scheme.toggle").as_deref(), Some("CmdOrCtrl+Shift+L"));
    }
}
