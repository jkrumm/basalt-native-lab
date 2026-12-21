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
#[path = "tests/actions.rs"]
mod tests;
