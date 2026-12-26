//! The one error of the surface: a kind the caller can branch on and a message.

use imageio::cache::CacheError;

/// Why a call failed. The kinds cross the bridge with their message.
#[derive(Debug, thiserror::Error, uniffi::Error)]
#[uniffi(flat_error)]
pub enum CoreError {
    /// No such photo, column, card or chapter.
    #[error("{0} not found")]
    NotFound(String),
    /// An estimate above 13.
    #[error("estimate {0} is outside 0 to 13")]
    InvalidEstimate(u8),
    /// A due date that is not a calendar day.
    #[error("due date {0:?} is not a calendar day (YYYY-MM-DD)")]
    InvalidDue(String),
    /// The dataset directory lacks a file, or one in it cannot be read.
    #[error("dataset: {0}")]
    Dataset(String),
    /// The database or the thumbnail cache could not be read or written.
    #[error("storage: {0}")]
    Storage(String),
    /// A photo could not be turned into a thumbnail.
    #[error("image: {0}")]
    Image(String),
}

pub(crate) type Result<T, E = CoreError> = std::result::Result<T, E>;

impl From<lab_core::Error> for CoreError {
    fn from(e: lab_core::Error) -> Self {
        use lab_core::Error as E;
        match e {
            E::NotFound(what) => Self::NotFound(what),
            E::InvalidEstimate(value) => Self::InvalidEstimate(value),
            E::InvalidDue(value) => Self::InvalidDue(value),
            E::Io(_)
            | E::ManifestMismatch { .. }
            | E::Manifest(_)
            | E::Reader { .. }
            | E::Fetch { .. } => Self::Dataset(e.to_string()),
            E::Sqlite(_) | E::Json(_) | E::SchemaVersion(_) | E::AlreadySeeded => {
                Self::Storage(e.to_string())
            }
        }
    }
}

impl From<CacheError> for CoreError {
    fn from(e: CacheError) -> Self {
        match e {
            CacheError::Load(_) => Self::Dataset(e.to_string()),
            CacheError::Io(_) => Self::Storage(e.to_string()),
            CacheError::BadKey(_) | CacheError::ZeroEdge | CacheError::Image(_) => {
                Self::Image(e.to_string())
            }
        }
    }
}
