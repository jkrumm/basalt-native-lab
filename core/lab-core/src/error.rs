//! The core's error type.

use std::path::PathBuf;

/// Every failure the core reports.
#[derive(Debug, thiserror::Error)]
pub enum Error {
    /// A SQLite call failed.
    #[error("sqlite: {0}")]
    Sqlite(#[from] rusqlite::Error),
    /// A file or directory could not be read or written.
    #[error("io: {0}")]
    Io(#[from] std::io::Error),
    /// A JSON document did not parse or serialise.
    #[error("json: {0}")]
    Json(#[from] serde_json::Error),
    /// The database was seeded from another manifest than the one given.
    #[error("database is seeded from manifest {found}, not {expected}")]
    ManifestMismatch {
        /// Hash of the manifest the caller passed.
        expected: String,
        /// Hash the database was seeded from.
        found: String,
    },
    /// The database file carries a schema version this build does not know.
    #[error("database schema version {0} is not supported")]
    SchemaVersion(i64),
    /// The board is already seeded.
    #[error("the board is already seeded")]
    AlreadySeeded,
    /// A photo, card or column does not exist.
    #[error("{0} not found")]
    NotFound(String),
    /// An estimate outside 0 to 13.
    #[error("estimate {0} is outside 0 to 13")]
    InvalidEstimate(u8),
    /// A due date that is not a calendar day.
    #[error("due date {0:?} is not a calendar day (YYYY-MM-DD)")]
    InvalidDue(String),
    /// The manifest does not say what it holds.
    #[error("manifest: {0}")]
    Manifest(String),
    /// A reader file is malformed.
    #[error("reader {path}: {reason}")]
    Reader {
        /// The offending file.
        path: PathBuf,
        /// What is wrong with it.
        reason: String,
    },
    /// A download failed.
    #[error("fetch {url}: {reason}")]
    Fetch {
        /// The URL asked for.
        url: String,
        /// Why it failed.
        reason: String,
    },
}

/// The core's result type.
pub type Result<T, E = Error> = std::result::Result<T, E>;
