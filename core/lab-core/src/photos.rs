//! The photo catalogue: the manifest rows in display order.

use crate::dataset::Manifest;
use crate::db::Db;
use crate::error::{Error, Result};
use rusqlite::{Row, Transaction, params};
use serde::Serialize;

/// One photo row.
#[derive(Debug, Clone, PartialEq, Eq, Serialize)]
pub struct Photo {
    /// The Open Images id.
    pub id: String,
    /// Where the file comes from.
    pub url: String,
    /// Lower-case hex sha256 of the file.
    pub sha256: String,
    /// Size of the file in bytes.
    pub bytes: u64,
    /// The photographer.
    pub author: String,
    /// The photographer's page.
    pub author_url: String,
    /// The photo's page.
    pub landing_url: String,
    /// The licence URL.
    pub licence: String,
    /// The photo's title.
    pub title: String,
}

const COLUMNS: &str = "id, url, sha256, bytes, author, author_url, landing_url, licence, title";

fn from_row(row: &Row<'_>) -> rusqlite::Result<Photo> {
    Ok(Photo {
        id: row.get(0)?,
        url: row.get(1)?,
        sha256: row.get(2)?,
        bytes: row.get::<_, i64>(3)? as u64,
        author: row.get(4)?,
        author_url: row.get(5)?,
        landing_url: row.get(6)?,
        licence: row.get(7)?,
        title: row.get(8)?,
    })
}

pub(crate) fn seed_in(tx: &Transaction<'_>, manifest: &Manifest) -> Result<()> {
    let mut insert = tx.prepare(&format!(
        "INSERT INTO photos (position, {COLUMNS}) VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9, ?10)"
    ))?;
    for (position, i) in manifest.images.iter().enumerate() {
        insert.execute(params![
            position as i64,
            i.id,
            i.url,
            i.sha256,
            i.bytes as i64,
            i.author,
            i.author_url,
            i.landing_url,
            i.licence,
            i.title
        ])?;
    }
    Ok(())
}

/// Number of photos.
pub fn count(db: &Db) -> Result<u64> {
    Ok(db
        .conn
        .query_row("SELECT COUNT(*) FROM photos", [], |r| r.get::<_, i64>(0))? as u64)
}

/// `limit` photos from display position `offset`.
pub fn page(db: &Db, offset: u64, limit: u64) -> Result<Vec<Photo>> {
    let mut stmt = db.conn.prepare(&format!(
        "SELECT {COLUMNS} FROM photos ORDER BY position LIMIT ?1 OFFSET ?2"
    ))?;
    let rows = stmt.query_map([limit as i64, offset as i64], from_row)?;
    Ok(rows.collect::<rusqlite::Result<_>>()?)
}

/// The photo with Open Images id `id`.
pub fn get(db: &Db, id: &str) -> Result<Photo> {
    let mut stmt = db
        .conn
        .prepare(&format!("SELECT {COLUMNS} FROM photos WHERE id = ?1"))?;
    let mut rows = stmt.query_map([id], from_row)?;
    match rows.next() {
        Some(photo) => Ok(photo?),
        None => Err(Error::NotFound(format!("photo {id}"))),
    }
}
