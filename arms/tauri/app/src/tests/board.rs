//! Tests of `board`.

use lab_core::{Db, board::board_digest};

use super::*;

fn card_ids(columns: &[Column], column: usize) -> Vec<i64> {
    columns[column].cards.iter().map(|c| c.id).collect()
}

#[test]
fn board_is_seeded_on_first_load() {
    let mut db = Db::open_in_memory().unwrap();
    let columns = load(&mut db).unwrap();
    assert_eq!(columns.len(), 4);
    assert!(columns.iter().all(|c| c.cards.len() == 200));
}

#[test]
fn board_move_survives_reopening_the_database() {
    let dir = tempfile::tempdir().unwrap();
    let path = dir.path().join("lab.db");
    let mut db = Db::open(&path).unwrap();
    let start = load(&mut db).unwrap();
    let id = start[0].cards[0].id;
    apply(
        &mut db,
        Some(Op::Move {
            id,
            column: start[1].id,
            position: 3,
        }),
    )
    .unwrap();
    drop(db);

    let after = load(&mut Db::open(&path).unwrap()).unwrap();
    assert_eq!(card_ids(&after, 1)[3], id);
    assert_eq!(after[0].cards.len(), 199);
}

#[test]
fn board_undo_and_redo_of_50_operations_return_the_exact_states() {
    let mut db = Db::open_in_memory().unwrap();
    load(&mut db).unwrap();
    let start = board_digest(&db).unwrap();
    for step in 0..50_usize {
        let columns = load(&mut db).unwrap();
        let from = step % 4;
        let card = &columns[from].cards[step * 7 % columns[from].cards.len()];
        let id = card.id;
        let op = match step % 4 {
            0 => Op::Move {
                id,
                column: columns[(from + 1) % 4].id,
                position: step,
            },
            1 => Op::Rename {
                id,
                title: format!("renamed {step}"),
            },
            2 => Op::Duplicate { id },
            _ => Op::Delete { id },
        };
        apply(&mut db, Some(op)).unwrap();
    }
    let end = board_digest(&db).unwrap();
    for _ in 0..50 {
        apply(&mut db, Some(Op::Undo)).unwrap();
    }
    assert_eq!(board_digest(&db).unwrap(), start);
    for _ in 0..50 {
        apply(&mut db, Some(Op::Redo)).unwrap();
    }
    assert_eq!(board_digest(&db).unwrap(), end);
}

#[test]
fn board_estimate_is_set_shown_undone_and_range_checked() {
    let mut db = Db::open_in_memory().unwrap();
    let start = load(&mut db).unwrap();
    let id = start[0].cards[0].id;
    assert_eq!(start[0].cards[0].estimate, None);
    let set = apply(
        &mut db,
        Some(Op::SetEstimate {
            id,
            estimate: Some(8),
        }),
    )
    .unwrap();
    assert_eq!(set[0].cards[0].estimate, Some(8));
    let undone = apply(&mut db, Some(Op::Undo)).unwrap();
    assert_eq!(undone[0].cards[0].estimate, None);
    assert!(
        apply(
            &mut db,
            Some(Op::SetEstimate {
                id,
                estimate: Some(14)
            })
        )
        .is_err()
    );
}

#[test]
fn board_ops_parse_from_the_page() {
    let op: Op = serde_json::from_str(r#"{"op":"move","id":1,"column":2,"position":0}"#).unwrap();
    assert!(matches!(
        op,
        Op::Move {
            id: 1,
            column: 2,
            position: 0
        }
    ));
    assert!(matches!(
        serde_json::from_str(r#"{"op":"undo"}"#),
        Ok(Op::Undo)
    ));
    let op: Op = serde_json::from_str(r#"{"op":"setEstimate","id":1,"estimate":null}"#).unwrap();
    assert!(matches!(
        op,
        Op::SetEstimate {
            id: 1,
            estimate: None
        }
    ));
}
