//! The arm's bridge to the lab: an nshm that links `lab-core`, `imageio` and `theme` directly. TSX imports it as
//! `lab-nsh`: `Library.open` first, then `Photos`, `Board`, `Reader` and `Theme`, whose functions carry the names of
//! `core/ffi`'s surface in camel case. `Lab` holds the signposts, the platform probes and the hello's photo count.
//!
//! Every call of those modules that touches a file is `async`, runs on a worker and rejects with the core's message.
//! `Lab.photoCount`, the hello's, still seeds on the calling thread: the arm's app opens through `Library`.

use std::path::Path;

use nsh_core::prelude::*;

mod board;
mod library;
mod photos;
mod platform;
mod reader;
mod theme;

pub use board::{Board, Card, Column};
pub use library::Library;
pub use photos::{Photo, Photos};
pub use reader::{Chapter, ChapterInfo, Reader, SeriesPoint};
pub use theme::{AccentPreset, Theme, ThemeSet};

/// The lab's manifest, the same bytes every arm seeds from.
const MANIFEST: &[u8] = include_bytes!("../../../../../dataset/manifest.json");

#[native_module("lab-nsh")]
fn native(registry: &mut Registry) {
    registry.module::<Lab>();
    registry.module::<Library>();
    registry.module::<Photos>();
    registry.module::<Board>();
    registry.module::<Reader>();
    registry.module::<Theme>();
}

/// The shared core, the signposts and the platform probes.
#[module]
pub struct Lab;

#[module]
impl Lab {
    /// Seeds the app's database through `lab-core` when it is empty and counts the photos.
    /// `dir` is TSX's `process.dataDir`: a module function cannot read nsh's `data_dir()`.
    /// Headless runs have no data directory (`null`): a temporary one then.
    pub fn photo_count(dir: Option<String>) -> Result<u32, String> {
        let dir = dir.map_or_else(|| std::env::temp_dir().join("lab-nsh-hello"), Into::into);
        count(&dir)
    }

    /// Emits `lab.ready` for Photos.
    pub fn ready() {
        platform::ready();
    }

    /// Emits `lab.presented`.
    pub fn presented() {
        platform::presented();
    }

    /// Whether the system asks for increased contrast; nsh itself does not report it.
    pub async fn increased_contrast() -> bool {
        run_on_main_thread(platform::increased_contrast)
            .await
            .unwrap_or(false)
    }

    /// The class names of the mounted views and, on the Mac, the accessibility tree, also printed to stderr.
    pub async fn view_dump() -> String {
        let dump = run_on_main_thread(platform::view_dump)
            .await
            .unwrap_or_else(|_| "view dump failed".to_owned());
        eprintln!("{dump}");
        dump
    }
}

fn count(dir: &Path) -> Result<u32, String> {
    let text = |e: &dyn std::fmt::Display| e.to_string();
    std::fs::create_dir_all(dir).map_err(|e| text(&e))?;
    let manifest = dir.join("manifest.json");
    std::fs::write(&manifest, MANIFEST).map_err(|e| text(&e))?;
    let mut db = lab_core::Db::open(&dir.join("lab.sqlite")).map_err(|e| text(&e))?;
    lab_core::seed(&mut db, &manifest).map_err(|e| text(&e))?;
    let photos = lab_core::photos::count(&db).map_err(|e| text(&e))?;
    u32::try_from(photos).map_err(|e| text(&e))
}

#[cfg(test)]
mod tests {
    #[test]
    fn counts_the_manifest_through_the_core() {
        let dir = std::env::temp_dir().join(format!("lab-nsh-{}", std::process::id()));
        assert_eq!(super::count(&dir), Ok(10_000));
        std::fs::remove_dir_all(dir).unwrap();
    }
}
