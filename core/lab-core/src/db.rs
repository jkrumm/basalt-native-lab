//! The SQLite file: schema, pragmas and the small `meta` table.

use crate::error::{Error, Result};
use rusqlite::{Connection, OptionalExtension, params};
use std::path::Path;

/// The schema version this build writes and reads (`PRAGMA user_version`).
pub const SCHEMA_VERSION: i64 = 1;

const SCHEMA: &str = "
CREATE TABLE photos (
    position    INTEGER NOT NULL,
    id          TEXT PRIMARY KEY,
    url         TEXT NOT NULL,
    sha256      TEXT NOT NULL,
    bytes       INTEGER NOT NULL,
    author      TEXT NOT NULL,
    author_url  TEXT NOT NULL,
    landing_url TEXT NOT NULL,
    licence     TEXT NOT NULL,
    title       TEXT NOT NULL
) WITHOUT ROWID;
CREATE UNIQUE INDEX photos_position ON photos (position);

CREATE TABLE columns (
    id       INTEGER PRIMARY KEY,
    position INTEGER NOT NULL,
    title    TEXT NOT NULL
);

CREATE TABLE cards (
    id        INTEGER PRIMARY KEY,
    column_id INTEGER NOT NULL REFERENCES columns (id),
    position  INTEGER NOT NULL,
    title     TEXT NOT NULL,
    body      TEXT NOT NULL,
    label     TEXT NOT NULL,
    created   INTEGER NOT NULL,
    estimate  INTEGER CHECK (estimate IS NULL OR estimate BETWEEN 0 AND 13)
);
CREATE INDEX cards_column ON cards (column_id, position);

CREATE TABLE meta (
    key   TEXT PRIMARY KEY,
    value TEXT NOT NULL
) WITHOUT ROWID;

CREATE TABLE history (
    seq     INTEGER PRIMARY KEY AUTOINCREMENT,
    changes TEXT NOT NULL
);
";

/// An open lab database (WAL, foreign keys on).
#[derive(Debug)]
pub struct Db {
    pub(crate) conn: Connection,
}

impl Db {
    /// Opens or creates the database at `path`.
    pub fn open(path: &Path) -> Result<Self> {
        Self::init(Connection::open(path)?)
    }

    /// An empty database in memory.
    pub fn open_in_memory() -> Result<Self> {
        Self::init(Connection::open_in_memory()?)
    }

    fn init(conn: Connection) -> Result<Self> {
        // journal_mode answers with a row; an in-memory database stays on "memory".
        conn.query_row("PRAGMA journal_mode = WAL", [], |_| Ok(()))?;
        conn.pragma_update(None, "foreign_keys", true)?;
        let version: i64 = conn.pragma_query_value(None, "user_version", |r| r.get(0))?;
        match version {
            0 => {
                let tx = conn.unchecked_transaction()?;
                tx.execute_batch(SCHEMA)?;
                tx.pragma_update(None, "user_version", SCHEMA_VERSION)?;
                tx.commit()?;
            }
            SCHEMA_VERSION => {}
            other => return Err(Error::SchemaVersion(other)),
        }
        // The due date is an added column under the same version: a build without it still opens this file.
        let has_due: bool = conn.query_row(
            "SELECT COUNT(*) FROM pragma_table_info('cards') WHERE name = 'due'",
            [],
            |r| r.get(0),
        )?;
        if !has_due {
            conn.execute_batch("ALTER TABLE cards ADD COLUMN due TEXT")?;
        }
        Ok(Self { conn })
    }

    /// The value stored under `key` in `meta`.
    pub fn meta(&self, key: &str) -> Result<Option<String>> {
        meta_get(&self.conn, key)
    }
}

pub(crate) fn meta_get(conn: &Connection, key: &str) -> Result<Option<String>> {
    Ok(conn
        .query_row("SELECT value FROM meta WHERE key = ?1", [key], |r| r.get(0))
        .optional()?)
}

pub(crate) fn meta_set(conn: &Connection, key: &str, value: &str) -> Result<()> {
    conn.execute(
        "INSERT INTO meta (key, value) VALUES (?1, ?2) ON CONFLICT (key) DO UPDATE SET value = excluded.value",
        params![key, value],
    )?;
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_new_file_is_wal_with_user_version_1() {
        let dir = tempfile::tempdir().unwrap();
        let db = Db::open(&dir.path().join("lab.db")).unwrap();
        let mode: String = db
            .conn
            .query_row("PRAGMA journal_mode", [], |r| r.get(0))
            .unwrap();
        let version: i64 = db
            .conn
            .pragma_query_value(None, "user_version", |r| r.get(0))
            .unwrap();
        assert_eq!(mode, "wal");
        assert_eq!(version, 1);
    }

    #[test]
    fn reopening_keeps_the_data() {
        let dir = tempfile::tempdir().unwrap();
        let path = dir.path().join("lab.db");
        meta_set(&Db::open(&path).unwrap().conn, "k", "v").unwrap();
        assert_eq!(
            Db::open(&path).unwrap().meta("k").unwrap().as_deref(),
            Some("v")
        );
    }

    #[test]
    fn a_file_without_the_due_column_gains_it_and_stays_version_1() {
        let dir = tempfile::tempdir().unwrap();
        let path = dir.path().join("lab.db");
        let conn = Connection::open(&path).unwrap();
        conn.execute_batch(SCHEMA).unwrap();
        conn.pragma_update(None, "user_version", SCHEMA_VERSION)
            .unwrap();
        conn.execute_batch(
            "INSERT INTO columns VALUES (1, 0, 'Backlog');
             INSERT INTO cards VALUES (1, 1, 0, 't', 'b', 'bug', 0, NULL);",
        )
        .unwrap();
        drop(conn);
        let db = Db::open(&path).unwrap();
        assert_eq!(crate::board::card(&db, 1).unwrap().due, None);
        let version: i64 = db
            .conn
            .pragma_query_value(None, "user_version", |r| r.get(0))
            .unwrap();
        assert_eq!(version, 1);
    }

    #[test]
    fn another_schema_version_is_refused() {
        let dir = tempfile::tempdir().unwrap();
        let path = dir.path().join("lab.db");
        let conn = Connection::open(&path).unwrap();
        conn.pragma_update(None, "user_version", 7).unwrap();
        drop(conn);
        assert!(matches!(Db::open(&path), Err(Error::SchemaVersion(7))));
    }
}
