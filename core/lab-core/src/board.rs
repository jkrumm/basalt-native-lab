//! The board: four columns of seeded cards, edits with a 100-deep undo and redo, and the estimate field.
//!
//! Every edit is one transaction. It loads the columns it touches, changes them in memory, renumbers positions
//! densely, and writes the rows that differ together with a history entry holding the before and after of each.
//! Undo and redo replay those entries, so the history lives in the file and survives a restart.

use crate::db::{Db, meta_get, meta_set};
use crate::error::{Error, Result};
use crate::rng::SplitMix64;
use rusqlite::{Connection, OptionalExtension, Row, Transaction, params};
use serde::{Deserialize, Serialize};
use sha2::{Digest, Sha256};
use std::collections::BTreeMap;

/// Seed of the board (the date the lab was decided).
pub const SEED: u64 = 20_261_221;
/// The column titles, left to right; the ids are 1 to 4.
pub const COLUMN_TITLES: [&str; 4] = ["Backlog", "Todo", "Doing", "Done"];
/// Cards seeded into every column.
pub const CARDS_PER_COLUMN: usize = 200;
/// The card labels.
pub const LABELS: [&str; 6] = ["bug", "feature", "chore", "design", "docs", "research"];
/// Edits undo can step back through.
pub const HISTORY_DEPTH: i64 = 100;
/// The highest estimate.
pub const MAX_ESTIMATE: u8 = 13;
/// Every this-many-th card is seeded with a due date.
pub const DUE_EVERY: i64 = 5;
/// The first and last seeded due date, in days from the seed day.
pub const DUE_SPREAD: (i64, i64) = (-7, 13);

/// 2026-01-01T00:00:00Z; seeded cards are created within the 365 days after.
const EPOCH: i64 = 1_767_225_600;
const HEAD_KEY: &str = "history_head";

const VERBS: [&str; 16] = [
    "fix", "review", "write", "ship", "refactor", "profile", "document", "measure", "polish",
    "split", "merge", "audit", "rename", "trim", "wire", "verify",
];
const ADJECTIVES: [&str; 16] = [
    "slow", "flaky", "shared", "stale", "native", "small", "fast", "broken", "quiet", "nested",
    "lazy", "public", "pinned", "generic", "thin", "dense",
];
const NOUNS: [&str; 16] = [
    "grid",
    "cache",
    "viewer",
    "palette",
    "sidebar",
    "theme",
    "token",
    "scroll",
    "sheet",
    "toolbar",
    "filmstrip",
    "decoder",
    "schema",
    "driver",
    "report",
    "launch",
];

/// A board column.
#[derive(Debug, Clone, PartialEq, Eq, Serialize)]
pub struct Column {
    /// Column id, 1 to 4.
    pub id: i64,
    /// Left-to-right order.
    pub position: i64,
    /// Column title.
    pub title: String,
}

/// A card.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct Card {
    /// Card id.
    pub id: i64,
    /// The column it is in.
    pub column_id: i64,
    /// Top-to-bottom order within the column, dense from 0.
    pub position: i64,
    /// Card title.
    pub title: String,
    /// Card body.
    pub body: String,
    /// One of [`LABELS`].
    pub label: String,
    /// Creation time, seconds since the Unix epoch.
    pub created: i64,
    /// Estimate 0 to 13, or none.
    pub estimate: Option<u8>,
    /// Due calendar day as `YYYY-MM-DD`, or none.
    pub due: Option<String>,
}

const CARD_COLUMNS: &str = "id, column_id, position, title, body, label, created, estimate, due";

fn card_from_row(row: &Row<'_>) -> rusqlite::Result<Card> {
    Ok(Card {
        id: row.get(0)?,
        column_id: row.get(1)?,
        position: row.get(2)?,
        title: row.get(3)?,
        body: row.get(4)?,
        label: row.get(5)?,
        created: row.get(6)?,
        estimate: row.get(7)?,
        due: row.get(8)?,
    })
}

fn capitalised(word: &str) -> String {
    let mut chars = word.chars();
    chars
        .next()
        .map_or_else(String::new, |c| c.to_uppercase().chain(chars).collect())
}

fn pick<'a>(rng: &mut SplitMix64, words: &[&'a str]) -> &'a str {
    words[rng.below(words.len() as u64) as usize]
}

fn seeded_card(rng: &mut SplitMix64, id: i64, column_id: i64, position: i64) -> Card {
    let title = format!(
        "{} {} {}",
        capitalised(pick(rng, &VERBS)),
        pick(rng, &ADJECTIVES),
        pick(rng, &NOUNS)
    );
    let sentences = 2 + rng.below(3);
    let body = (0..sentences)
        .map(|_| {
            format!(
                "{} the {} {} and {} the {} {}.",
                capitalised(pick(rng, &VERBS)),
                pick(rng, &ADJECTIVES),
                pick(rng, &NOUNS),
                pick(rng, &VERBS),
                pick(rng, &ADJECTIVES),
                pick(rng, &NOUNS)
            )
        })
        .collect::<Vec<_>>()
        .join(" ");
    let label = pick(rng, &LABELS).to_string();
    let created = EPOCH + rng.below(365 * 86_400) as i64;
    Card {
        id,
        column_id,
        position,
        title,
        body,
        label,
        created,
        estimate: None,
        due: None,
    }
}

pub(crate) fn seed_in(tx: &Transaction<'_>) -> Result<()> {
    let existing: i64 = tx.query_row("SELECT COUNT(*) FROM columns", [], |r| r.get(0))?;
    if existing > 0 {
        return Err(Error::AlreadySeeded);
    }
    let mut rng = SplitMix64::new(SEED);
    let mut next_id = 1;
    for (index, title) in COLUMN_TITLES.iter().enumerate() {
        let column_id = index as i64 + 1;
        tx.execute(
            "INSERT INTO columns (id, position, title) VALUES (?1, ?2, ?3)",
            params![column_id, index as i64, title],
        )?;
        for position in 0..CARDS_PER_COLUMN as i64 {
            insert_card(tx, &seeded_card(&mut rng, next_id, column_id, position))?;
            next_id += 1;
        }
    }
    seed_due(tx)
}

/// Gives every [`DUE_EVERY`]th card, in id order, the next day of [`DUE_SPREAD`], starting over after the last. The
/// seed day is today in local time, the day an arm compares a due date with.
fn seed_due(tx: &Transaction<'_>) -> Result<()> {
    let (first, last) = DUE_SPREAD;
    tx.execute(
        "UPDATE cards SET due = date('now', 'localtime', printf('%+d days', (id / ?1 - 1) % ?2 + ?3))
         WHERE id % ?1 = 0",
        params![DUE_EVERY, last - first + 1, first],
    )?;
    Ok(())
}

/// Writes 4 columns of 200 cards from splitmix64 seed 20261221; refuses a board that is already seeded.
pub fn seed(db: &mut Db) -> Result<()> {
    let tx = db.conn.transaction()?;
    seed_in(&tx)?;
    tx.commit()?;
    Ok(())
}

fn insert_card(conn: &Connection, c: &Card) -> Result<()> {
    conn.execute(
        &format!(
            "INSERT OR REPLACE INTO cards ({CARD_COLUMNS}) VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9)"
        ),
        params![
            c.id,
            c.column_id,
            c.position,
            c.title,
            c.body,
            c.label,
            c.created,
            c.estimate,
            c.due
        ],
    )?;
    Ok(())
}

/// The columns, left to right.
pub fn columns(db: &Db) -> Result<Vec<Column>> {
    let mut stmt = db
        .conn
        .prepare("SELECT id, position, title FROM columns ORDER BY position")?;
    let rows = stmt.query_map([], |r| {
        Ok(Column {
            id: r.get(0)?,
            position: r.get(1)?,
            title: r.get(2)?,
        })
    })?;
    Ok(rows.collect::<rusqlite::Result<_>>()?)
}

fn load_column(conn: &Connection, column_id: i64) -> Result<Vec<Card>> {
    let mut stmt = conn.prepare(&format!(
        "SELECT {CARD_COLUMNS} FROM cards WHERE column_id = ?1 ORDER BY position, id"
    ))?;
    let rows = stmt.query_map([column_id], card_from_row)?;
    Ok(rows.collect::<rusqlite::Result<_>>()?)
}

/// The cards of a column, top to bottom.
pub fn cards(db: &Db, column_id: i64) -> Result<Vec<Card>> {
    load_column(&db.conn, column_id)
}

/// One card.
pub fn card(db: &Db, id: i64) -> Result<Card> {
    db.conn
        .query_row(
            &format!("SELECT {CARD_COLUMNS} FROM cards WHERE id = ?1"),
            [id],
            card_from_row,
        )
        .optional()?
        .ok_or_else(|| Error::NotFound(format!("card {id}")))
}

/// Number of columns.
pub fn count_columns(db: &Db) -> Result<u64> {
    Ok(db
        .conn
        .query_row("SELECT COUNT(*) FROM columns", [], |r| r.get::<_, i64>(0))? as u64)
}

/// Number of cards.
pub fn count_cards(db: &Db) -> Result<u64> {
    Ok(db
        .conn
        .query_row("SELECT COUNT(*) FROM cards", [], |r| r.get::<_, i64>(0))? as u64)
}

/// sha256 over every card in board order (column, position, then the content fields); equal digests mean equal boards.
pub fn board_digest(db: &Db) -> Result<String> {
    let mut stmt = db.conn.prepare(
        "SELECT column_id, position, title, body, label, created, estimate, due FROM cards ORDER BY column_id, position, id",
    )?;
    let mut rows = stmt.query([])?;
    let mut hasher = Sha256::new();
    while let Some(r) = rows.next()? {
        let estimate: Option<i64> = r.get(6)?;
        let due: Option<String> = r.get(7)?;
        let line = format!(
            "{}\x1f{}\x1f{}\x1f{}\x1f{}\x1f{}\x1f{}\x1f{}\n",
            r.get::<_, i64>(0)?,
            r.get::<_, i64>(1)?,
            r.get::<_, String>(2)?,
            r.get::<_, String>(3)?,
            r.get::<_, String>(4)?,
            r.get::<_, i64>(5)?,
            estimate.map_or_else(String::new, |e| e.to_string()),
            due.unwrap_or_default()
        );
        hasher.update(line.as_bytes());
    }
    Ok(crate::dataset::hex(&hasher.finalize()))
}

/// The cards of the columns an edit touches, held in memory.
#[derive(Debug, Clone)]
struct Layout {
    columns: BTreeMap<i64, Vec<Card>>,
}

impl Layout {
    fn load(conn: &Connection, column_ids: &[i64]) -> Result<Self> {
        let mut columns = BTreeMap::new();
        for &id in column_ids {
            let exists: Option<i64> = conn
                .query_row("SELECT id FROM columns WHERE id = ?1", [id], |r| r.get(0))
                .optional()?;
            if exists.is_none() {
                return Err(Error::NotFound(format!("column {id}")));
            }
            columns.insert(id, load_column(conn, id)?);
        }
        Ok(Self { columns })
    }

    fn column_mut(&mut self, id: i64) -> Result<&mut Vec<Card>> {
        self.columns
            .get_mut(&id)
            .ok_or_else(|| Error::NotFound(format!("column {id}")))
    }

    fn locate(&self, card_id: i64) -> Result<(i64, usize)> {
        self.columns
            .iter()
            .find_map(|(column, cards)| {
                cards
                    .iter()
                    .position(|c| c.id == card_id)
                    .map(|i| (*column, i))
            })
            .ok_or_else(|| Error::NotFound(format!("card {card_id}")))
    }

    fn card_mut(&mut self, card_id: i64) -> Result<&mut Card> {
        let (column, index) = self.locate(card_id)?;
        Ok(&mut self.column_mut(column)?[index])
    }

    fn renumber(&mut self) {
        for (column, cards) in &mut self.columns {
            for (position, card) in cards.iter_mut().enumerate() {
                card.column_id = *column;
                card.position = position as i64;
            }
        }
    }

    fn by_id(&self) -> BTreeMap<i64, &Card> {
        self.columns.values().flatten().map(|c| (c.id, c)).collect()
    }
}

/// One card's state before and after an edit; `None` is absent.
#[derive(Debug, Serialize, Deserialize)]
struct Change {
    id: i64,
    before: Option<Card>,
    after: Option<Card>,
}

fn apply(tx: &Transaction<'_>, changes: &[Change], forward: bool) -> Result<()> {
    for change in changes {
        match if forward {
            &change.after
        } else {
            &change.before
        } {
            None => {
                tx.execute("DELETE FROM cards WHERE id = ?1", [change.id])?;
            }
            Some(card) => insert_card(tx, card)?,
        }
    }
    Ok(())
}

fn head(conn: &Connection) -> Result<i64> {
    Ok(meta_get(conn, HEAD_KEY)?
        .and_then(|v| v.parse().ok())
        .unwrap_or(0))
}

fn record(tx: &Transaction<'_>, changes: &[Change]) -> Result<()> {
    let head = head(tx)?;
    tx.execute("DELETE FROM history WHERE seq > ?1", [head])?;
    tx.execute(
        "INSERT INTO history (changes) VALUES (?1)",
        [serde_json::to_string(changes)?],
    )?;
    let seq = tx.last_insert_rowid();
    tx.execute(
        "DELETE FROM history WHERE seq IN (SELECT seq FROM history ORDER BY seq DESC LIMIT -1 OFFSET ?1)",
        [HISTORY_DEPTH],
    )?;
    meta_set(tx, HEAD_KEY, &seq.to_string())
}

/// An edit in flight: its transaction and the touched columns before and after.
struct Edit<'a> {
    tx: Transaction<'a>,
    before: Layout,
    after: Layout,
}

impl<'a> Edit<'a> {
    /// Starts an edit of card `card_id` that may also touch the `also` columns.
    fn begin(db: &'a mut Db, card_id: i64, also: &[i64]) -> Result<Self> {
        let tx = db.conn.transaction()?;
        let column: i64 = tx
            .query_row(
                "SELECT column_id FROM cards WHERE id = ?1",
                [card_id],
                |r| r.get(0),
            )
            .optional()?
            .ok_or_else(|| Error::NotFound(format!("card {card_id}")))?;
        let mut ids = vec![column];
        ids.extend(also.iter().copied().filter(|c| *c != column));
        let before = Layout::load(&tx, &ids)?;
        let after = before.clone();
        Ok(Self { tx, before, after })
    }

    /// Writes the rows that differ and one history entry; an edit that changes nothing leaves no entry.
    fn finish(mut self) -> Result<()> {
        self.after.renumber();
        let (before, after) = (self.before.by_id(), self.after.by_id());
        let mut ids: Vec<i64> = before.keys().chain(after.keys()).copied().collect();
        ids.sort_unstable();
        ids.dedup();
        let changes: Vec<Change> = ids
            .into_iter()
            .filter(|id| before.get(id) != after.get(id))
            .map(|id| Change {
                id,
                before: before.get(&id).map(|c| (*c).clone()),
                after: after.get(&id).map(|c| (*c).clone()),
            })
            .collect();
        if !changes.is_empty() {
            apply(&self.tx, &changes, true)?;
            record(&self.tx, &changes)?;
        }
        self.tx.commit()?;
        Ok(())
    }
}

fn now() -> i64 {
    std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .map_or(EPOCH, |d| d.as_secs() as i64)
}

/// Moves a card to `to_position` of `to_column` (clamped to the end), within or across columns.
pub fn move_card(db: &mut Db, id: i64, to_column: i64, to_position: usize) -> Result<()> {
    let mut edit = Edit::begin(db, id, &[to_column])?;
    let (from, index) = edit.after.locate(id)?;
    let card = edit.after.column_mut(from)?.remove(index);
    let target = edit.after.column_mut(to_column)?;
    target.insert(to_position.min(target.len()), card);
    edit.finish()
}

/// Changes a card's title.
pub fn rename_card(db: &mut Db, id: i64, title: &str) -> Result<()> {
    let mut edit = Edit::begin(db, id, &[])?;
    edit.after.card_mut(id)?.title = title.to_string();
    edit.finish()
}

/// Inserts a copy of a card right below it, created now; returns the copy's id.
pub fn duplicate_card(db: &mut Db, id: i64) -> Result<i64> {
    let mut edit = Edit::begin(db, id, &[])?;
    let new_id: i64 = edit
        .tx
        .query_row("SELECT COALESCE(MAX(id), 0) + 1 FROM cards", [], |r| {
            r.get(0)
        })?;
    let (column, index) = edit.after.locate(id)?;
    let mut copy = edit.after.column_mut(column)?[index].clone();
    copy.id = new_id;
    copy.created = now();
    edit.after.column_mut(column)?.insert(index + 1, copy);
    edit.finish()?;
    Ok(new_id)
}

/// Deletes a card.
pub fn delete_card(db: &mut Db, id: i64) -> Result<()> {
    let mut edit = Edit::begin(db, id, &[])?;
    let (column, index) = edit.after.locate(id)?;
    edit.after.column_mut(column)?.remove(index);
    edit.finish()
}

/// A card's estimate; seeded cards have none.
pub fn card_estimate(db: &Db, id: i64) -> Result<Option<u8>> {
    Ok(card(db, id)?.estimate)
}

/// Sets a card's estimate to 0 to 13, or clears it with `None`; anything above 13 is an error.
pub fn set_estimate(db: &mut Db, id: i64, estimate: Option<u8>) -> Result<()> {
    if let Some(value) = estimate.filter(|v| *v > MAX_ESTIMATE) {
        return Err(Error::InvalidEstimate(value));
    }
    let mut edit = Edit::begin(db, id, &[])?;
    edit.after.card_mut(id)?.estimate = estimate;
    edit.finish()
}

/// Sets a card's due date to a calendar day `YYYY-MM-DD`, or clears it with `None`; anything else is an error.
pub fn set_card_due(db: &mut Db, id: i64, due: Option<&str>) -> Result<()> {
    if let Some(day) = due {
        // SQLite rolls an impossible day over (02-30 is 03-02) and drops a time, so only a plain day reads back.
        let is_day: bool = db
            .conn
            .query_row("SELECT date(?1) IS ?1", [day], |r| r.get(0))?;
        if !is_day {
            return Err(Error::InvalidDue(day.to_string()));
        }
    }
    let mut edit = Edit::begin(db, id, &[])?;
    edit.after.card_mut(id)?.due = due.map(str::to_string);
    edit.finish()
}

/// Reverts the latest edit still applied; `false` when there is none.
pub fn undo(db: &mut Db) -> Result<bool> {
    let tx = db.conn.transaction()?;
    let entry: Option<(i64, String)> = tx
        .query_row(
            "SELECT seq, changes FROM history WHERE seq <= ?1 ORDER BY seq DESC LIMIT 1",
            [head(&tx)?],
            |r| Ok((r.get(0)?, r.get(1)?)),
        )
        .optional()?;
    let Some((seq, json)) = entry else {
        return Ok(false);
    };
    apply(&tx, &serde_json::from_str::<Vec<Change>>(&json)?, false)?;
    let previous: i64 = tx.query_row(
        "SELECT COALESCE(MAX(seq), 0) FROM history WHERE seq < ?1",
        [seq],
        |r| r.get(0),
    )?;
    meta_set(&tx, HEAD_KEY, &previous.to_string())?;
    tx.commit()?;
    Ok(true)
}

/// Re-applies the edit undo reverted last; `false` when there is none.
pub fn redo(db: &mut Db) -> Result<bool> {
    let tx = db.conn.transaction()?;
    let entry: Option<(i64, String)> = tx
        .query_row(
            "SELECT seq, changes FROM history WHERE seq > ?1 ORDER BY seq LIMIT 1",
            [head(&tx)?],
            |r| Ok((r.get(0)?, r.get(1)?)),
        )
        .optional()?;
    let Some((seq, json)) = entry else {
        return Ok(false);
    };
    apply(&tx, &serde_json::from_str::<Vec<Change>>(&json)?, true)?;
    meta_set(&tx, HEAD_KEY, &seq.to_string())?;
    tx.commit()?;
    Ok(true)
}

#[cfg(test)]
mod tests {
    use super::*;

    fn seeded() -> Db {
        let mut db = Db::open_in_memory().unwrap();
        seed(&mut db).unwrap();
        db
    }

    fn titles(db: &Db, column: i64) -> Vec<String> {
        cards(db, column)
            .unwrap()
            .into_iter()
            .map(|c| c.title)
            .collect()
    }

    #[test]
    fn seeds_four_columns_of_200_with_no_estimates() {
        let db = seeded();
        assert_eq!(count_columns(&db).unwrap(), 4);
        assert_eq!(count_cards(&db).unwrap(), 800);
        for column in columns(&db).unwrap() {
            let cards = cards(&db, column.id).unwrap();
            assert_eq!(cards.len(), 200);
            assert!(
                cards
                    .iter()
                    .enumerate()
                    .all(|(i, c)| c.position == i as i64 && c.estimate.is_none())
            );
            assert!(cards.iter().all(|c| LABELS.contains(&c.label.as_str())));
        }
    }

    #[test]
    fn all_six_labels_occur() {
        let db = seeded();
        let all: Vec<Card> = (1..=4).flat_map(|c| cards(&db, c).unwrap()).collect();
        assert!(LABELS.iter().all(|l| all.iter().any(|c| c.label == *l)));
    }

    #[test]
    fn two_databases_have_the_same_digest_and_it_moves_with_an_edit() {
        let (mut a, b) = (seeded(), seeded());
        assert_eq!(board_digest(&a).unwrap(), board_digest(&b).unwrap());
        rename_card(&mut a, 1, "changed").unwrap();
        assert_ne!(board_digest(&a).unwrap(), board_digest(&b).unwrap());
    }

    #[test]
    fn a_seeded_board_is_not_seeded_again() {
        let mut db = seeded();
        assert!(matches!(seed(&mut db), Err(Error::AlreadySeeded)));
    }

    #[test]
    fn move_within_a_column_reorders() {
        let mut db = seeded();
        let before = titles(&db, 1);
        let first = cards(&db, 1).unwrap()[0].id;
        move_card(&mut db, first, 1, 2).unwrap();
        let after = titles(&db, 1);
        assert_eq!(after[2], before[0]);
        assert_eq!(after[0], before[1]);
        assert_eq!(after.len(), 200);
    }

    #[test]
    fn move_across_columns_keeps_positions_dense() {
        let mut db = seeded();
        let moved = cards(&db, 1).unwrap()[5].clone();
        move_card(&mut db, moved.id, 3, 0).unwrap();
        let (src, dst) = (cards(&db, 1).unwrap(), cards(&db, 3).unwrap());
        assert_eq!((src.len(), dst.len()), (199, 201));
        assert_eq!(dst[0].id, moved.id);
        assert!(src.iter().enumerate().all(|(i, c)| c.position == i as i64));
        assert!(
            dst.iter()
                .enumerate()
                .all(|(i, c)| c.position == i as i64 && c.column_id == 3)
        );
    }

    #[test]
    fn a_position_past_the_end_clamps_to_the_end() {
        let mut db = seeded();
        let id = cards(&db, 1).unwrap()[0].id;
        move_card(&mut db, id, 2, 9_999).unwrap();
        assert_eq!(cards(&db, 2).unwrap().last().unwrap().id, id);
    }

    #[test]
    fn moving_to_a_missing_column_or_card_is_an_error() {
        let mut db = seeded();
        assert!(matches!(
            move_card(&mut db, 1, 9, 0),
            Err(Error::NotFound(_))
        ));
        assert!(matches!(
            move_card(&mut db, 99_999, 1, 0),
            Err(Error::NotFound(_))
        ));
    }

    #[test]
    fn rename_duplicate_and_delete() {
        let mut db = seeded();
        rename_card(&mut db, 3, "New title").unwrap();
        assert_eq!(card(&db, 3).unwrap().title, "New title");

        let copy = duplicate_card(&mut db, 3).unwrap();
        let column = cards(&db, card(&db, 3).unwrap().column_id).unwrap();
        assert_eq!(column.len(), 201);
        assert_eq!(column[2].id, 3);
        assert_eq!(column[3].id, copy);
        assert_eq!(column[3].title, "New title");

        delete_card(&mut db, 3).unwrap();
        assert!(matches!(card(&db, 3), Err(Error::NotFound(_))));
        assert_eq!(count_cards(&db).unwrap(), 800);
    }

    #[test]
    fn undo_and_redo_restore_every_kind_of_edit() {
        let mut db = seeded();
        let start = board_digest(&db).unwrap();
        move_card(&mut db, 1, 4, 10).unwrap();
        rename_card(&mut db, 2, "x").unwrap();
        let copy = duplicate_card(&mut db, 5).unwrap();
        delete_card(&mut db, 6).unwrap();
        set_estimate(&mut db, copy, Some(8)).unwrap();
        let end = board_digest(&db).unwrap();

        for _ in 0..5 {
            assert!(undo(&mut db).unwrap());
        }
        assert!(!undo(&mut db).unwrap());
        assert_eq!(board_digest(&db).unwrap(), start);
        for _ in 0..5 {
            assert!(redo(&mut db).unwrap());
        }
        assert!(!redo(&mut db).unwrap());
        assert_eq!(board_digest(&db).unwrap(), end);
    }

    #[test]
    fn a_new_edit_clears_redo() {
        let mut db = seeded();
        rename_card(&mut db, 1, "a").unwrap();
        assert!(undo(&mut db).unwrap());
        rename_card(&mut db, 1, "b").unwrap();
        assert!(!redo(&mut db).unwrap());
        assert_eq!(card(&db, 1).unwrap().title, "b");
    }

    #[test]
    fn undo_is_100_deep() {
        let mut db = seeded();
        let original = card(&db, 1).unwrap().title;
        for n in 0..101 {
            rename_card(&mut db, 1, &format!("t{n}")).unwrap();
        }
        let mut undone = 0;
        while undo(&mut db).unwrap() {
            undone += 1;
        }
        assert_eq!(undone, 100);
        assert_eq!(card(&db, 1).unwrap().title, "t0");
        assert_ne!(original, "t0");
    }

    #[test]
    fn an_edit_that_changes_nothing_leaves_no_history() {
        let mut db = seeded();
        let title = card(&db, 1).unwrap().title;
        rename_card(&mut db, 1, &title).unwrap();
        assert!(!undo(&mut db).unwrap());
    }

    #[test]
    fn estimate_is_seeded_null_set_cleared_and_14_is_rejected() {
        let mut db = seeded();
        assert_eq!(card_estimate(&db, 1).unwrap(), None);
        set_estimate(&mut db, 1, Some(0)).unwrap();
        assert_eq!(card_estimate(&db, 1).unwrap(), Some(0));
        set_estimate(&mut db, 1, Some(13)).unwrap();
        assert_eq!(card_estimate(&db, 1).unwrap(), Some(13));
        assert!(matches!(
            set_estimate(&mut db, 1, Some(14)),
            Err(Error::InvalidEstimate(14))
        ));
        assert_eq!(card_estimate(&db, 1).unwrap(), Some(13));
        set_estimate(&mut db, 1, None).unwrap();
        assert_eq!(card_estimate(&db, 1).unwrap(), None);
    }

    fn day(db: &Db, offset: i64) -> String {
        db.conn
            .query_row(
                "SELECT date('now', 'localtime', printf('%+d days', ?1))",
                [offset],
                |r| r.get(0),
            )
            .unwrap()
    }

    #[test]
    fn every_fifth_card_is_seeded_due_from_7_days_ago_to_13_ahead() {
        let db = seeded();
        let due = |id| card(&db, id).unwrap().due;
        let all: Vec<Card> = (1..=4).flat_map(|c| cards(&db, c).unwrap()).collect();
        assert!(all.iter().all(|c| c.due.is_some() == (c.id % 5 == 0)));
        assert_eq!(all.iter().filter(|c| c.due.is_some()).count(), 160);
        assert_eq!(due(5), Some(day(&db, -7)));
        assert_eq!(due(40), Some(day(&db, 0)));
        assert_eq!(due(105), Some(day(&db, 13)));
        assert_eq!(due(110), Some(day(&db, -7)));
    }

    #[test]
    fn a_due_date_is_set_cleared_undone_redone_and_copied() {
        let mut db = seeded();
        let due = |db: &Db, id| card(db, id).unwrap().due;
        set_card_due(&mut db, 1, Some("2028-02-29")).unwrap();
        let copy = duplicate_card(&mut db, 1).unwrap();
        assert_eq!(due(&db, copy).as_deref(), Some("2028-02-29"));
        set_card_due(&mut db, 1, None).unwrap();
        assert_eq!(due(&db, 1), None);

        assert!(undo(&mut db).unwrap());
        assert_eq!(due(&db, 1).as_deref(), Some("2028-02-29"));
        assert!(undo(&mut db).unwrap() && undo(&mut db).unwrap());
        assert_eq!(due(&db, 1), None);
        assert!(redo(&mut db).unwrap());
        assert_eq!(due(&db, 1).as_deref(), Some("2028-02-29"));
    }

    #[test]
    fn only_a_calendar_day_is_a_due_date() {
        let mut db = seeded();
        for bad in [
            "",
            "today",
            "2027-02-29",
            "2027-13-01",
            "2027-1-5",
            "2027-01-05 09:00",
        ] {
            assert!(
                matches!(set_card_due(&mut db, 1, Some(bad)), Err(Error::InvalidDue(d)) if d == bad),
                "{bad}"
            );
        }
        assert!(!undo(&mut db).unwrap());
        assert!(matches!(
            set_card_due(&mut db, 99_999, None),
            Err(Error::NotFound(_))
        ));
    }

    #[test]
    fn edits_and_history_survive_a_reopen() {
        let dir = tempfile::tempdir().unwrap();
        let path = dir.path().join("lab.db");
        let mut db = Db::open(&path).unwrap();
        seed(&mut db).unwrap();
        let start = board_digest(&db).unwrap();
        rename_card(&mut db, 1, "kept").unwrap();
        drop(db);

        let mut db = Db::open(&path).unwrap();
        assert_eq!(card(&db, 1).unwrap().title, "kept");
        assert!(undo(&mut db).unwrap());
        assert_eq!(board_digest(&db).unwrap(), start);
    }
}
