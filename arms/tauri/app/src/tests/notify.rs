//! Tests of `notify`: which notifications are pending.

use std::cell::RefCell;

use lab_core::{Db, board};

use super::*;

/// A center that holds what it is given, as the system does with a permission.
#[derive(Default)]
struct Fake(RefCell<Vec<Reminder>>);

impl Center for Fake {
    fn ask(&self, answered: Box<dyn Fn() + Send>) {
        answered();
    }

    fn replace(&self, wanted: &[Reminder]) -> usize {
        self.0.replace(wanted.to_vec());
        wanted.len()
    }
}

fn now(hour: u32) -> Now {
    Now {
        today: "2028-03-10".to_owned(),
        hour,
    }
}

/// A board whose only due dates are the ones given.
fn board_with(dates: &[(i64, &str)]) -> Db {
    let mut db = Db::open_in_memory().unwrap();
    board::seed(&mut db).unwrap();
    for column in board::columns(&db).unwrap() {
        for card in board::cards(&db, column.id).unwrap() {
            if card.due.is_some() {
                board::set_card_due(&mut db, card.id, None).unwrap();
            }
        }
    }
    for (id, day) in dates {
        board::set_card_due(&mut db, *id, Some(day)).unwrap();
    }
    db
}

fn cards(list: &[Reminder]) -> Vec<i64> {
    list.iter().map(|r| r.card).collect()
}

#[test]
fn a_card_is_pending_while_its_nine_o_clock_is_ahead() {
    let db = board_with(&[(1, "2028-03-09"), (2, "2028-03-10"), (3, "2028-03-11")]);
    assert_eq!(cards(&wanted(&db, &now(8)).unwrap()), [2, 3]);
    assert_eq!(cards(&wanted(&db, &now(9)).unwrap()), [3]);
}

#[test]
fn pending_is_ordered_by_day_and_follows_every_change() {
    let mut db = board_with(&[(1, "2028-05-01"), (2, "2028-04-01")]);
    let center = Fake::default();
    let line = |db: &Db, center: &Fake| sync(db, center, &now(8)).unwrap();
    assert_eq!(line(&db, &center), "lab.due-pending 2");
    assert_eq!(cards(&center.0.borrow()), [2, 1]);

    let copy = board::duplicate_card(&mut db, 1).unwrap();
    assert_eq!(line(&db, &center), "lab.due-pending 3");
    board::delete_card(&mut db, copy).unwrap();
    assert_eq!(line(&db, &center), "lab.due-pending 2");
    board::set_card_due(&mut db, 1, Some("2028-01-01")).unwrap();
    assert_eq!(line(&db, &center), "lab.due-pending 1");
    board::undo(&mut db).unwrap();
    assert_eq!(line(&db, &center), "lab.due-pending 2");
    board::redo(&mut db).unwrap();
    assert_eq!(line(&db, &center), "lab.due-pending 1");
    board::set_card_due(&mut db, 2, None).unwrap();
    assert_eq!(line(&db, &center), "lab.due-pending 0");
}
