//! The shared core of the Basalt Lab: one SQLite file with the photo catalogue and the board, the reader corpus,
//! and the control hooks every arm calls. Synchronous by design; an arm brings its own threads.

pub mod board;
pub mod controls;
pub mod dataset;
pub mod db;
pub mod error;
pub mod photos;
pub mod reader;
pub mod rng;

pub use db::Db;
pub use error::{Error, Result};

use std::path::Path;

const MANIFEST_KEY: &str = "manifest_sha256";

/// What `seed` did.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Seeded {
    /// The photos and the board were written.
    Fresh,
    /// The database was already seeded from this manifest; nothing changed.
    Unchanged,
}

/// Fills an empty database with the photos of the manifest at `manifest_path` and the seeded board, recording
/// the manifest's sha256. A database seeded from another manifest is refused.
pub fn seed(db: &mut Db, manifest_path: &Path) -> Result<Seeded> {
    let bytes = std::fs::read(manifest_path)?;
    let hash = dataset::sha256_hex(&bytes);
    if let Some(found) = db.meta(MANIFEST_KEY)? {
        return if found == hash {
            Ok(Seeded::Unchanged)
        } else {
            Err(Error::ManifestMismatch {
                expected: hash,
                found,
            })
        };
    }
    let manifest = dataset::Manifest::parse(&bytes)?;
    let tx = db.conn.transaction()?;
    photos::seed_in(&tx, &manifest)?;
    // An arm may have seeded the board alone before the harness names a manifest; its cards stay.
    match board::seed_in(&tx) {
        Ok(()) | Err(Error::AlreadySeeded) => {}
        Err(e) => return Err(e),
    }
    db::meta_set(&tx, MANIFEST_KEY, &hash)?;
    tx.commit()?;
    Ok(Seeded::Fresh)
}

/// The numbers `lab stats` prints.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Stats {
    /// Photos in the catalogue.
    pub photos: u64,
    /// Board columns.
    pub columns: u64,
    /// Board cards.
    pub cards: u64,
    /// Words of the reader corpus.
    pub reader_words: usize,
    /// Rows of the series.
    pub series_points: usize,
    /// [`board::board_digest`].
    pub board_digest: String,
}

/// Counts the database and the reader corpus under `reader_dir`.
pub fn stats(db: &Db, reader_dir: &Path) -> Result<Stats> {
    Ok(Stats {
        photos: photos::count(db)?,
        columns: board::count_columns(db)?,
        cards: board::count_cards(db)?,
        reader_words: reader::reader_words(reader_dir)?,
        series_points: reader::series(reader_dir)?.len(),
        board_digest: board::board_digest(db)?,
    })
}
