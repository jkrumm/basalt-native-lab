//! The board, with the core's undo.
//!
//! Each call takes the database on its own worker: await a write before the call that depends on it.

use lab_core::board;
use nsh_core::prelude::*;

use crate::library::{Open, message, narrow, with_open};

/// A board column.
#[derive(Debug, Clone, PartialEq, Eq, JsObject)]
pub struct Column {
    /// Column id.
    pub id: u32,
    /// Left-to-right order.
    pub position: u32,
    /// Column title.
    pub title: String,
}

/// A card.
#[derive(Debug, Clone, PartialEq, Eq, JsObject)]
pub struct Card {
    /// Card id.
    pub id: u32,
    /// The column it is in.
    pub column_id: u32,
    /// Top-to-bottom order within the column, dense from 0.
    pub position: u32,
    /// Card title.
    pub title: String,
    /// Card body.
    pub body: String,
    /// One of bug, feature, chore, design, docs, research.
    pub label: String,
    /// Creation time, seconds since the Unix epoch.
    pub created: u32,
    /// Estimate 0 to 13, or none.
    pub estimate: Option<u32>,
    /// Due calendar day as `YYYY-MM-DD`, or none.
    pub due: Option<String>,
}

fn column(c: board::Column) -> Result<Column, String> {
    Ok(Column {
        id: narrow(c.id)?,
        position: narrow(c.position)?,
        title: c.title,
    })
}

fn card(c: board::Card) -> Result<Card, String> {
    Ok(Card {
        id: narrow(c.id)?,
        column_id: narrow(c.column_id)?,
        position: narrow(c.position)?,
        created: narrow(c.created)?,
        title: c.title,
        body: c.body,
        label: c.label,
        estimate: c.estimate.map(u32::from),
        due: c.due,
    })
}

fn columns(open: &Open) -> Result<Vec<Column>, String> {
    board::columns(&open.db())
        .map_err(message)?
        .into_iter()
        .map(column)
        .collect()
}

fn cards(open: &Open, column_id: u32) -> Result<Vec<Card>, String> {
    board::cards(&open.db(), column_id.into())
        .map_err(message)?
        .into_iter()
        .map(card)
        .collect()
}

fn move_card(open: &Open, id: u32, to_column: u32, to_position: u32) -> Result<(), String> {
    board::move_card(
        &mut open.db(),
        id.into(),
        to_column.into(),
        to_position as usize,
    )
    .map_err(message)
}

fn set_estimate(open: &Open, id: u32, estimate: Option<u32>) -> Result<(), String> {
    let estimate = estimate
        .map(u8::try_from)
        .transpose()
        .map_err(|_| "estimate is outside 0 to 13".to_owned())?;
    board::set_estimate(&mut open.db(), id.into(), estimate).map_err(message)
}

fn undo(open: &Open) -> Result<bool, String> {
    board::undo(&mut open.db()).map_err(message)
}

fn redo(open: &Open) -> Result<bool, String> {
    board::redo(&mut open.db()).map_err(message)
}

/// The board.
#[module]
pub struct Board;

#[module]
impl Board {
    /// The board's columns, left to right.
    pub async fn columns() -> Result<Vec<Column>, String> {
        with_open(columns).await
    }

    /// The cards of a column, top to bottom; empty for a column that does not exist.
    pub async fn cards(column_id: u32) -> Result<Vec<Card>, String> {
        with_open(move |open| cards(open, column_id)).await
    }

    /// Moves a card to `toPosition` of `toColumn` (clamped to the end), within or across columns.
    pub async fn move_card(id: u32, to_column: u32, to_position: u32) -> Result<(), String> {
        with_open(move |open| move_card(open, id, to_column, to_position)).await
    }

    /// Changes a card's title.
    pub async fn rename_card(id: u32, title: String) -> Result<(), String> {
        with_open(move |open| {
            board::rename_card(&mut open.db(), id.into(), &title).map_err(message)
        })
        .await
    }

    /// Inserts a copy of a card right below it and returns the copy's id.
    pub async fn duplicate_card(id: u32) -> Result<u32, String> {
        with_open(move |open| {
            narrow(board::duplicate_card(&mut open.db(), id.into()).map_err(message)?)
        })
        .await
    }

    /// Deletes a card.
    pub async fn delete_card(id: u32) -> Result<(), String> {
        with_open(move |open| board::delete_card(&mut open.db(), id.into()).map_err(message)).await
    }

    /// Sets a card's estimate to 0 to 13, or clears it.
    pub async fn set_card_estimate(id: u32, estimate: Option<u32>) -> Result<(), String> {
        with_open(move |open| set_estimate(open, id, estimate)).await
    }

    /// Sets a card's due date to a calendar day `YYYY-MM-DD`, or clears it.
    pub async fn set_card_due(id: u32, due: Option<String>) -> Result<(), String> {
        with_open(move |open| {
            board::set_card_due(&mut open.db(), id.into(), due.as_deref()).map_err(message)
        })
        .await
    }

    /// Reverts the latest board edit still applied; `false` when there is none. The history survives a restart.
    pub async fn undo() -> Result<bool, String> {
        with_open(undo).await
    }

    /// Re-applies the board edit undo reverted last; `false` when there is none.
    pub async fn redo() -> Result<bool, String> {
        with_open(redo).await
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::library::fixture::{lab, reopen};

    /// The ids of the first two columns and the first card of the first.
    fn start(open: &Open) -> (u32, u32, u32) {
        let columns = columns(open).unwrap();
        let (from, to) = (columns[0].id, columns[1].id);
        (from, to, cards(open, from).unwrap()[0].id)
    }

    fn ids(open: &Open, column: u32) -> Vec<u32> {
        cards(open, column)
            .unwrap()
            .into_iter()
            .map(|c| c.id)
            .collect()
    }

    #[test]
    fn board_move_persists() {
        let (dir, open) = lab();
        let (from, to, id) = start(&open);
        move_card(&open, id, to, 0).unwrap();
        drop(open);
        let open = reopen(dir.path());
        assert_eq!(ids(&open, to)[0], id);
        assert!(!ids(&open, from).contains(&id));
    }

    #[test]
    fn board_edit_persists() {
        let (dir, open) = lab();
        let (from, _, id) = start(&open);
        board::rename_card(&mut open.db(), id.into(), "Ship the board").unwrap();
        drop(open);
        let open = reopen(dir.path());
        assert_eq!(cards(&open, from).unwrap()[0].title, "Ship the board");
    }

    #[test]
    fn board_undo_redo() {
        let (_dir, open) = lab();
        let (from, to, id) = start(&open);
        let before = ids(&open, from);
        assert_eq!(undo(&open), Ok(false));
        move_card(&open, id, to, 0).unwrap();
        assert_eq!(undo(&open), Ok(true));
        assert_eq!(ids(&open, from), before);
        assert_eq!(redo(&open), Ok(true));
        assert_eq!(ids(&open, to)[0], id);
        assert_eq!(redo(&open), Ok(false));
    }
}
