//! Lab > Run measurement: starts the owner-lane runner on this arm (PROTOCOL.md section 4). The runner is the program
//! named by `LAB_RUNNER`; without it the item does nothing.

use std::{
    ffi::OsString,
    io,
    path::PathBuf,
    process::{Child, Command},
};

/// The program `LAB_RUNNER` names, if it is set to something.
pub fn program(value: Option<OsString>) -> Option<PathBuf> {
    value.filter(|v| !v.is_empty()).map(PathBuf::from)
}

/// Starts the runner for `arm` with the arm id in `LAB_ARM`. `None`: no runner is configured.
pub fn start(runner: Option<OsString>, arm: &str) -> Option<io::Result<Child>> {
    program(runner).map(|program| Command::new(program).env("LAB_ARM", arm).spawn())
}

#[cfg(test)]
#[path = "tests/runner.rs"]
mod tests;
