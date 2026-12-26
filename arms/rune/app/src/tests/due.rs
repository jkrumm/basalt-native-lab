//! C2: the groups of "Due" with their boundaries, the pending notifications through the port, the screen, and that
//! every card action is offered by each surface that reads the table.

use std::{cell::RefCell, path::PathBuf, rc::Rc};

use lab_core::{
    Db,
    board::{self, Card},
};
use rune::{Env, Key, KeyEvent, Mods, Runtime, Shortcut};

use crate::{
    Screen, State, actions, board as ui,
    due::{self, Day, Group, Notifier, Now, Reminder},
    view,
};

const TODAY: Day = Day {
    year: 2026,
    month: 12,
    day: 28,
};

fn now(hour: u32) -> Now {
    Now { day: TODAY, hour }
}

fn card(id: i64, title: &str, due: Option<Day>) -> Card {
    Card {
        id,
        column_id: 1,
        position: id,
        title: title.to_owned(),
        body: String::new(),
        label: String::new(),
        created: 0,
        estimate: None,
        due: due.map(Day::iso),
    }
}

#[test]
fn due_days_cross_months_and_years() {
    assert_eq!(TODAY.plus(4).iso(), "2027-01-01");
    assert_eq!(TODAY.plus(-28).iso(), "2026-11-30");
    assert_eq!(
        Day::parse("2028-02-29").unwrap().plus(1).iso(),
        "2028-03-01"
    );
    assert_eq!(TODAY.short(), "28 Dec");
}

#[test]
fn due_groups_split_at_today_and_the_seventh_day() {
    for (offset, group) in [
        (-1, Group::Overdue),
        (0, Group::Today),
        (1, Group::Week),
        (7, Group::Week),
        (8, Group::Later),
    ] {
        assert_eq!(Group::of(TODAY.plus(offset), TODAY), group, "{offset}");
    }
}

#[test]
fn due_list_orders_by_date_then_title_and_leaves_empty_groups_out() {
    let cards = [
        card(1, "b", Some(TODAY.plus(20))),
        card(2, "b", Some(TODAY.plus(-1))),
        card(3, "a", Some(TODAY.plus(-1))),
        card(4, "z", Some(TODAY.plus(-3))),
        card(5, "none", None),
    ];
    let found: Vec<(Group, Vec<i64>)> = due::grouped(&cards, TODAY)
        .into_iter()
        .map(|(g, rows)| (g, rows.iter().map(|d| d.card.id).collect()))
        .collect();
    assert_eq!(
        found,
        [(Group::Overdue, vec![4, 3, 2]), (Group::Later, vec![1])]
    );
}

#[test]
fn due_pending_is_today_before_nine_and_every_later_day() {
    let cards = [
        card(1, "past", Some(TODAY.plus(-1))),
        card(2, "today", Some(TODAY)),
        card(3, "tomorrow", Some(TODAY.plus(1))),
        card(4, "none", None),
    ];
    let ids = |hour| -> Vec<i64> {
        due::reminders(&cards, now(hour))
            .iter()
            .map(|r| r.card)
            .collect()
    };
    assert_eq!(ids(8), [2, 3]);
    assert_eq!(ids(9), [3]);
}

type Log = Rc<RefCell<Vec<(Vec<Reminder>, bool)>>>;

struct Record(Log);

impl Notifier for Record {
    fn sync(&mut self, pending: &[Reminder], ask: bool) {
        self.0.borrow_mut().push((pending.to_vec(), ask));
    }
}

/// A seeded board with no due date, and what was handed to the system.
struct Board {
    rt: Runtime<State>,
    log: Log,
    file: PathBuf,
    t: f64,
}

impl Drop for Board {
    fn drop(&mut self) {
        let _ = std::fs::remove_file(&self.file);
    }
}

impl Board {
    fn new(name: &str, phone: bool) -> Self {
        let file =
            std::env::temp_dir().join(format!("lab-rune-due-{name}-{}.db", std::process::id()));
        let _ = std::fs::remove_file(&file);
        let mut db = Db::open(&file).expect("temp db");
        board::seed(&mut db).expect("seed");
        for id in (board::DUE_EVERY..=800).step_by(board::DUE_EVERY as usize) {
            board::set_card_due(&mut db, id, None).expect("clear");
        }
        let log = Log::default();
        let mut state = State {
            phone,
            screen: Screen::Board,
            db: Some(db),
            ..State::default()
        };
        state.due.now = Some(now(8));
        state.due.notifier = Some(Box::new(Record(Rc::clone(&log))));
        state.load_board();
        let size = if phone {
            (393.0, 852.0)
        } else {
            (1280.0, 800.0)
        };
        let mut rt = Runtime::new(state, view, size, Env::new(false, 2.0));
        rt.frame(0.0);
        Self {
            rt,
            log,
            file,
            t: 0.0,
        }
    }

    fn frame(&mut self) {
        self.t += 1.0;
        self.rt.frame(self.t);
        self.t += 1.0;
        self.rt.frame(self.t);
    }

    fn click(&mut self, key: &str) {
        let (x, y) = self.rt.find(key).unwrap_or_else(|| panic!("no {key}"));
        self.rt.pointer_down(x, y);
        self.rt.pointer_up(x, y);
        self.frame();
    }

    fn right_click(&mut self, key: &str) {
        let (x, y) = self.rt.find(key).unwrap_or_else(|| panic!("no {key}"));
        self.rt.secondary_down(x, y);
        self.rt.secondary_up(x, y);
        self.frame();
    }

    /// The ids pending after the last change.
    fn pending(&self) -> Vec<i64> {
        let log = self.log.borrow();
        let (pending, _) = log.last().expect("a sync");
        pending.iter().map(|r| r.card).collect()
    }

    fn set_due(&mut self, id: i64, day: Option<Day>) {
        self.rt.update(|s, tx| s.set_due(id, day, tx));
        self.frame();
    }

    fn run(&mut self, id: i64, action: &str) {
        self.rt.update(|s, tx| {
            s.select_card(id, tx);
            s.perform(action, tx);
        });
        self.frame();
    }

    fn act(&mut self, f: fn(&mut State, &mut rune::Tx)) {
        self.rt.update(f);
        self.frame();
    }
}

#[test]
fn due_pending_follows_every_change() {
    let mut b = Board::new("pending", false);
    assert_eq!(b.pending(), Vec::<i64>::new());
    b.set_due(1, Some(TODAY.plus(2)));
    assert_eq!(b.pending(), [1]);
    assert!(
        b.log.borrow().last().expect("sync").1,
        "a date that is set asks for permission"
    );
    b.set_due(1, Some(TODAY.plus(-2)));
    assert_eq!(b.pending(), Vec::<i64>::new());
    b.set_due(1, Some(TODAY.plus(3)));
    b.run(1, "card.duplicate");
    assert_eq!(b.pending().len(), 2);
    b.run(1, "card.delete");
    assert_eq!(b.pending().len(), 1);
    b.act(|s, tx| s.undo(tx));
    assert_eq!(b.pending().len(), 2);
    b.act(|s, tx| s.redo(tx));
    assert_eq!(b.pending().len(), 1);
    b.act(|s, tx| s.undo(tx));
    b.set_due(1, None);
    assert_eq!(b.pending().len(), 1);
    assert!(
        !b.log.borrow().last().expect("sync").1,
        "clearing asks for nothing"
    );
}

#[test]
fn due_date_is_set_and_cleared_from_the_card() {
    let mut b = Board::new("picker", false);
    let id = b.rt.state.board.cards[0][0].id;
    b.right_click(&format!("card-{id}"));
    b.click("menu-due");
    assert!(b.rt.find("date-control").is_some());
    b.rt.state.due.picker.as_mut().expect("picker").draft = TODAY.plus(-1);
    b.click("due-set");
    assert!(b.rt.state.due.picker.is_none());
    let badge =
        b.rt.elements()
            .into_iter()
            .find(|e| e.key.as_deref() == Some(format!("due-{id}").as_str()))
            .expect("badge");
    assert_eq!(badge.label.as_deref(), Some("Due 27 Dec, overdue"));
    b.right_click(&format!("card-{id}"));
    b.click("menu-due");
    b.click("due-clear");
    assert!(b.rt.find(&format!("due-{id}")).is_none());
}

#[test]
fn due_screen_says_when_nothing_is_dated_and_opens_a_card_on_the_board() {
    for phone in [false, true] {
        let mut b = Board::new(if phone { "screen-phone" } else { "screen" }, phone);
        b.act(|s, tx| s.navigate(Screen::Due, tx));
        assert!(b.rt.find("due-empty").is_some());
        // Far down the last column: id 800.
        b.set_due(800, Some(TODAY));
        b.set_due(1, Some(TODAY.plus(30)));
        assert!(b.rt.find("due-group-Today").is_some());
        assert!(b.rt.find("due-group-Later").is_some());
        assert!(b.rt.find("due-group-Overdue").is_none());
        b.click("due-row-800");
        b.frame();
        b.frame();
        assert_eq!(b.rt.state.screen, Screen::Board);
        assert_eq!(b.rt.state.board.selected, Some(800));
        let card =
            b.rt.elements()
                .into_iter()
                .find(|e| e.key.as_deref() == Some("card-800"))
                .expect("the card is mounted");
        let [x, y, w, h] = card.rect;
        let width = if phone { 393.0 } else { 1280.0 };
        assert!(
            x >= 0.0 && x + w <= width + 1.0 && y >= 0.0 && y + h <= 852.0,
            "in view: {:?}",
            card.rect
        );
    }
}

/// The card actions the declaration allows on a card.
fn allowed(s: &State, id: i64) -> Vec<&'static actions::Action> {
    actions::card_actions()
        .filter(|(_, c)| (c.allowed)(s, id))
        .map(|(a, _)| a)
        .collect()
}

#[test]
fn due_every_card_action_is_in_the_context_menu_menu_bar_palette_and_search_sheet() {
    let ids: Vec<&str> = actions::card_actions().map(|(a, _)| a.id).collect();
    for id in [
        "card.edit",
        "card.estimate",
        "card.due",
        "card.to-backlog",
        "card.to-done",
        "card.up",
        "card.down",
        "card.left",
        "card.right",
        "board.sort",
        "card.duplicate",
        "card.delete",
    ] {
        assert!(ids.contains(&id), "{id} is declared");
    }
    for phone in [false, true] {
        let mut b = Board::new(if phone { "offer-phone" } else { "offer" }, phone);
        // A card with neighbours on every side.
        let id = b.rt.state.board.cards[1][5].id;
        b.rt.update(|s, tx| s.select_card(id, tx));
        b.frame();
        let offered = allowed(&b.rt.state, id);
        assert_eq!(offered.len(), ids.len() - 1, "all but the own column");
        let bar: Vec<(String, bool)> = actions::menu_items_for(&b.rt.state)
            .map(|i| (i.item_id().to_owned(), i.is_enabled()))
            .collect();
        for a in &offered {
            assert!(bar.contains(&(a.id.to_owned(), true)), "menu bar: {}", a.id);
            a.shortcut.parse::<Shortcut>().expect("a shortcut");
            b.rt.state.board.query = rune::TextEdit::new(a.title);
            assert!(
                ui::results(&b.rt.state)
                    .iter()
                    .any(|(p, _)| *p == ui::Pick::Command(a.id)),
                "palette or search sheet: {}",
                a.id
            );
        }
        assert!(bar.contains(&("card.to-todo".to_owned(), false)));
        let keys: Vec<&str> = offered
            .iter()
            .map(|a| a.card.as_ref().expect("card").key)
            .collect();
        b.rt.update(|s, _| {
            s.board.menu = None;
        });
        b.right_click(&format!("card-{id}"));
        for key in keys {
            assert!(b.rt.find(key).is_some(), "context menu: {key}");
        }
        assert!(b.rt.find("menu-move-1").is_none(), "not to its own column");
    }
}

#[test]
fn due_card_actions_are_off_without_a_card_off_the_board_and_while_editing() {
    let mut b = Board::new("off", false);
    let off = |s: &State| actions::card_actions().all(|(a, _)| !a.enabled(s));
    assert!(off(&b.rt.state), "no card selected");
    let id = b.rt.state.board.cards[1][5].id;
    b.rt.update(|s, tx| s.select_card(id, tx));
    assert!(!off(&b.rt.state));
    b.run(id, "card.edit");
    assert!(off(&b.rt.state), "while a title is edited");
    b.act(|s, tx| s.navigate(Screen::Photos, tx));
    assert!(off(&b.rt.state), "off the board");
    b.rt.state.board.query = rune::TextEdit::new("Duplicate Card");
    b.rt.state.board.selected = None;
    assert!(
        !ui::results(&b.rt.state)
            .iter()
            .any(|(p, _)| matches!(p, ui::Pick::Command("card.duplicate")))
    );
}

#[test]
fn due_shortcuts_run_the_declared_action_on_the_phone() {
    let mut b = Board::new("phone-shortcut", true);
    let id = b.rt.state.board.cards[0][0].id;
    b.click(&format!("card-{id}"));
    b.rt.key(KeyEvent {
        key: Key::Command('d'),
        mods: Mods {
            cmd: true,
            ..Mods::NONE
        },
    });
    b.frame();
    assert_eq!(b.rt.state.counts.cards, 801);
}
