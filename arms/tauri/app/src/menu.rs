//! The menu bar, built from the action table (SPEC SH4). `plan` is the pure part: which action sits in which menu.
//! `build` turns the plan into the native menu, one item per action with the action's id.

use tauri::{
    AppHandle, Manager,
    menu::{Menu, MenuItemBuilder, PredefinedMenuItem, SubmenuBuilder},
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

/// The menu bar: the app menu, Edit (so text fields copy and paste), the table's menus and Window.
pub fn build(app: &AppHandle, table: &Table) -> tauri::Result<Menu<tauri::DynRuntime>> {
    let name = app.package_info().name.clone();
    let mut bar = tauri::menu::MenuBuilder::new(app);
    for group in plan(table) {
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
            let mut item = MenuItemBuilder::with_id(action.id.as_str(), &action.label);
            if let Some(key) = &action.accelerator {
                item = item.accelerator(key);
            }
            sub = sub.item(&item.build(app)?);
        }
        if group.menu == "View" {
            sub = sub
                .separator()
                .item(&PredefinedMenuItem::fullscreen(app, None)?);
        }
        bar = bar.item(&sub.build()?);
        if group.menu == "App" {
            bar = bar.item(&edit_menu(app)?);
        }
    }
    let window = SubmenuBuilder::new(app, "Window")
        .item(&PredefinedMenuItem::minimize(app, None)?)
        .item(&PredefinedMenuItem::maximize(app, None)?)
        .item(&PredefinedMenuItem::close_window(app, None)?)
        .build()?;
    bar.item(&window).build()
}

fn edit_menu(app: &AppHandle) -> tauri::Result<tauri::menu::Submenu<tauri::DynRuntime>> {
    SubmenuBuilder::new(app, "Edit")
        .item(&PredefinedMenuItem::undo(app, None)?)
        .item(&PredefinedMenuItem::redo(app, None)?)
        .separator()
        .item(&PredefinedMenuItem::cut(app, None)?)
        .item(&PredefinedMenuItem::copy(app, None)?)
        .item(&PredefinedMenuItem::paste(app, None)?)
        .item(&PredefinedMenuItem::select_all(app, None)?)
        .build()
}

/// Looks up the main window, for the menu items that show it.
pub fn main_window(app: &AppHandle) -> Option<tauri::WebviewWindow> {
    app.get_webview_window("main")
}

#[cfg(test)]
mod tests {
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
        assert_eq!(names, ["App", "Go", "View", "Lab"]);
        let go: Vec<&str> = plan[1].actions.iter().map(|a| a.id.as_str()).collect();
        assert_eq!(
            go,
            [
                "screen.photos",
                "screen.board",
                "screen.reader",
                "screen.theme"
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
}
