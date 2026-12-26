//! The menu bar, built from the action table (SPEC SH4). `plan` is the pure part: which action sits in which menu.
//! `build` turns the plan into the native menu, one item per action with the action's id.

use tauri::{
    AppHandle, Manager,
    menu::{Menu, MenuItemBuilder, MenuItemKind, PredefinedMenuItem, SubmenuBuilder},
};

use crate::actions::{Action, Table};

/// One menu of the bar and the actions in it.
#[derive(Debug, PartialEq, Eq)]
pub struct Group<'a> {
    /// The menu's name as the table gives it.
    pub menu: &'a str,
    /// Its actions, in table order.
    pub actions: Vec<&'a Action>,
}

/// The actions of `table` grouped by menu, in the order of `table.menus`.
pub fn plan(table: &Table) -> Vec<Group<'_>> {
    table
        .menus
        .iter()
        .map(|menu| Group {
            menu,
            actions: table.actions.iter().filter(|a| &a.menu == menu).collect(),
        })
        .collect()
}

/// The ids of every item of the plan, in menu order.
pub fn ids<'a>(plan: &[Group<'a>]) -> Vec<&'a str> {
    plan.iter()
        .flat_map(|g| g.actions.iter().map(|a| a.id.as_str()))
        .collect()
}

/// The menu bar: the app menu, the table's menus (Edit adds the clipboard items, so text fields copy and paste) and Window.
pub fn build(app: &AppHandle, table: &Table) -> tauri::Result<Menu<tauri::DynRuntime>> {
    let name = app.package_info().name.clone();
    let mut bar = tauri::menu::MenuBuilder::new(app);
    for group in plan(table) {
        if group.menu == "Edit" {
            bar = bar.item(&edit_menu(app, &group.actions)?);
            continue;
        }
        let mut sub = SubmenuBuilder::new(
            app,
            if group.menu == "App" {
                name.as_str()
            } else {
                group.menu
            },
        );
        if group.menu == "App" {
            sub = sub
                .item(&PredefinedMenuItem::hide(app, None)?)
                .item(&PredefinedMenuItem::hide_others(app, None)?)
                .item(&PredefinedMenuItem::show_all(app, None)?)
                .separator();
        }
        for action in &group.actions {
            sub = sub.item(&item(app, action)?);
        }
        if group.menu == "View" {
            sub = sub
                .separator()
                .item(&PredefinedMenuItem::fullscreen(app, None)?);
        }
        bar = bar.item(&sub.build()?);
    }
    let window = SubmenuBuilder::new(app, "Window")
        .item(&PredefinedMenuItem::minimize(app, None)?)
        .item(&PredefinedMenuItem::maximize(app, None)?)
        .item(&PredefinedMenuItem::close_window(app, None)?)
        .build()?;
    bar.item(&window).build()
}

fn item(
    app: &AppHandle,
    action: &Action,
) -> tauri::Result<tauri::menu::MenuItem<tauri::DynRuntime>> {
    let mut item = MenuItemBuilder::with_id(action.id.as_str(), &action.label);
    if let Some(key) = &action.accelerator {
        item = item.accelerator(key);
    }
    item.build(app)
}

/// Edit: the table's undo and redo (the board's history; the page hands a focused text field its own) and the
/// clipboard items.
fn edit_menu(
    app: &AppHandle,
    actions: &[&Action],
) -> tauri::Result<tauri::menu::Submenu<tauri::DynRuntime>> {
    let mut sub = SubmenuBuilder::new(app, "Edit");
    for action in actions {
        sub = sub.item(&item(app, action)?);
    }
    sub.separator()
        .item(&PredefinedMenuItem::cut(app, None)?)
        .item(&PredefinedMenuItem::copy(app, None)?)
        .item(&PredefinedMenuItem::paste(app, None)?)
        // No predefined Select All: it would take Cmd-A before the table's `photos.select-all`, which does its job too.
        .build()
}

/// Enables every item of the table's menus except the `disabled` ids.
pub fn enable(items: &[MenuItemKind<tauri::DynRuntime>], disabled: &[String]) {
    for item in items {
        match item {
            MenuItemKind::Submenu(sub) => {
                if let Ok(items) = sub.items() {
                    enable(&items, disabled);
                }
            }
            MenuItemKind::MenuItem(entry) => {
                let id = entry.id().as_ref();
                if crate::actions::table().actions.iter().any(|a| a.id == id) {
                    let _ = entry.set_enabled(!disabled.iter().any(|d| d == id));
                }
            }
            _ => {}
        }
    }
}

/// Looks up the main window, for the menu items that show it.
pub fn main_window(app: &AppHandle) -> Option<tauri::WebviewWindow> {
    app.get_webview_window("main")
}

#[cfg(test)]
#[path = "tests/menu.rs"]
mod tests;
