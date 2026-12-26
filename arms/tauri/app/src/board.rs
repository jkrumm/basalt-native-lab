//! The board's commands (SPEC B1 to B7): each runs one core operation and answers with the whole board, so the page
//! draws what the core holds and keeps no board of its own. Undo and redo are the core's history.

use lab_core::{Db, board};
use serde::{Deserialize, Serialize};
use tauri::{AppHandle, State};

use crate::{state::Lab, tray};

/// A card as the board draws it.
#[derive(Debug, PartialEq, Eq, Serialize)]
pub struct Card {
    /// Card id.
    pub id: i64,
    /// Title.
    pub title: String,
    /// Label.
    pub label: String,
    /// Estimate 0 to 13, or none.
    pub estimate: Option<u8>,
    /// Due calendar day `YYYY-MM-DD`, or none.
    pub due: Option<String>,
}

/// A column and its cards, top to bottom.
#[derive(Debug, PartialEq, Eq, Serialize)]
pub struct Column {
    /// Column id.
    pub id: i64,
    /// Title.
    pub title: String,
    /// The cards.
    pub cards: Vec<Card>,
}

/// One change to the board.
#[derive(Debug, Clone, Deserialize)]
#[serde(tag = "op", rename_all = "camelCase")]
pub enum Op {
    /// Moves a card to `position` of `column`.
    Move {
        /// The card.
        id: i64,
        /// The target column.
        column: i64,
        /// The card's final index there.
        position: usize,
    },
    /// Renames a card.
    Rename {
        /// The card.
        id: i64,
        /// Its new title.
        title: String,
    },
    /// Inserts a copy below a card.
    Duplicate {
        /// The card.
        id: i64,
    },
    /// Sets a card's estimate, or clears it with `None`.
    SetEstimate {
        /// The card.
        id: i64,
        /// 0 to 13, or none.
        estimate: Option<u8>,
    },
    /// Sets a card's due day, or clears it with `None`.
    SetDue {
        /// The card.
        id: i64,
        /// `YYYY-MM-DD`, or none.
        due: Option<String>,
    },
    /// Deletes a card.
    Delete {
        /// The card.
        id: i64,
    },
    /// Reverts the latest edit.
    Undo,
    /// Re-applies the edit reverted last.
    Redo,
}

/// The board; an empty database gets the core's seeded board first.
pub fn load(db: &mut Db) -> lab_core::Result<Vec<Column>> {
    if board::count_columns(db)? == 0 {
        board::seed(db)?;
    }
    board::columns(db)?
        .into_iter()
        .map(|column| {
            Ok(Column {
                id: column.id,
                title: column.title,
                cards: board::cards(db, column.id)?
                    .into_iter()
                    .map(|c| Card {
                        id: c.id,
                        title: c.title,
                        label: c.label,
                        estimate: c.estimate,
                        due: c.due,
                    })
                    .collect(),
            })
        })
        .collect()
}

/// Runs `op` (none reads only) and returns the board after it.
pub fn apply(db: &mut Db, op: Option<Op>) -> lab_core::Result<Vec<Column>> {
    match op {
        None => {}
        Some(Op::Move {
            id,
            column,
            position,
        }) => board::move_card(db, id, column, position)?,
        Some(Op::Rename { id, title }) => board::rename_card(db, id, &title)?,
        Some(Op::Duplicate { id }) => {
            board::duplicate_card(db, id)?;
        }
        Some(Op::SetEstimate { id, estimate }) => board::set_estimate(db, id, estimate)?,
        Some(Op::SetDue { id, due }) => board::set_card_due(db, id, due.as_deref())?,
        Some(Op::Delete { id }) => board::delete_card(db, id)?,
        Some(Op::Undo) => {
            board::undo(db)?;
        }
        Some(Op::Redo) => {
            board::redo(db)?;
        }
    }
    load(db)
}

/// The page's one door to the board, off the UI thread.
#[tauri::command(async)]
pub fn lab_board(
    app: AppHandle,
    lab: State<'_, Lab>,
    op: Option<Op>,
) -> Result<Vec<Column>, String> {
    let changed = op.is_some();
    let dated = matches!(&op, Some(Op::SetDue { due: Some(_), .. }));
    let columns = lab
        .with_db_mut(|db| apply(db, op))
        .map_err(|e| e.to_string())?;
    // A read counts too: the first one of an empty database seeds the board the tray counts.
    tray::refresh(&app);
    #[cfg(target_os = "macos")]
    if changed {
        crate::notify::macos::changed(dated);
    }
    #[cfg(not(target_os = "macos"))]
    let _ = (changed, dated);
    Ok(columns)
}

#[cfg(test)]
#[path = "tests/board.rs"]
mod tests;
