//! One error type: a message and the exit code it maps to (1 refused data, 2 usage or I/O, 3 a failed gate).

use std::fmt;

/// An error with the process exit code it ends in.
#[derive(Debug)]
pub struct Error {
    /// Exit code of the process.
    pub code: u8,
    /// What went wrong, one or a few lines.
    pub msg: String,
}

/// `Result` with the sampler's [`Error`].
pub type Result<T> = std::result::Result<T, Error>;

impl Error {
    /// Exit 2: bad arguments, a missing file, an I/O failure.
    pub fn usage(msg: impl Into<String>) -> Self {
        Self {
            code: 2,
            msg: msg.into(),
        }
    }

    /// Exit 1: the data is refused (a mixed campaign, an unknown env).
    pub fn refused(msg: impl Into<String>) -> Self {
        Self {
            code: 1,
            msg: msg.into(),
        }
    }

    /// Exit 3: a run gate failed; the message names the gate.
    pub fn gate(name: &str, detail: &str) -> Self {
        Self {
            code: 3,
            msg: format!("gate {name} failed: {detail}"),
        }
    }
}

impl fmt::Display for Error {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.write_str(&self.msg)
    }
}

impl std::error::Error for Error {}

impl From<std::io::Error> for Error {
    fn from(e: std::io::Error) -> Self {
        Self::usage(e.to_string())
    }
}

impl From<serde_json::Error> for Error {
    fn from(e: serde_json::Error) -> Self {
        Self::usage(e.to_string())
    }
}
