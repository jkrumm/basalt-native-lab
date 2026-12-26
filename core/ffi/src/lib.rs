//! The one UniFFI surface over the shared core. The Swift package `LabCore` and the React Native package in `rn/` are
//! both generated from this crate; Rune and Tauri link `lab-core` and `imageio` directly.
//!
//! One object, [`Core`], and plain synchronous calls: no async, no callbacks. An arm brings its own threads; every method
//! may be called from any of them. Images cross as file paths.

mod controls;
mod error;
mod records;
mod signpost;

pub use controls::Control;
pub use error::CoreError;
pub use records::{Card, Chapter, ChapterInfo, Column, Photo, SeriesPoint};

use controls::Controls;
use error::Result;
use imageio::cache::Cache;
use lab_core::controls::ThreadSleeper;
use lab_core::{Db, board, dataset, photos, reader};
use records::narrow;
use std::path::{Path, PathBuf};
use std::sync::{Arc, Mutex, MutexGuard, PoisonError};

uniffi::setup_scaffolding!();

/// The thumbnail cache's cap: 1 GiB, as the lab sets it for every arm.
const CACHE_CAP: u64 = 1 << 30;

/// A screen of the app, as `lab.ready` names it.
#[derive(Debug, Clone, Copy, PartialEq, Eq, uniffi::Enum)]
pub enum Screen {
    /// The photo grid.
    Photos,
    /// The board.
    Board,
    /// The reader.
    Reader,
    /// The theme screen.
    Theme,
}

/// The open lab: its database, its dataset directory and its thumbnail cache.
#[derive(uniffi::Object)]
pub struct Core {
    db: Mutex<Db>,
    dataset_dir: PathBuf,
    cache: Cache,
    /// Read on first use and kept: the corpus is about 300 KB and never changes under a running app.
    chapters: Mutex<Option<Arc<Vec<reader::Chapter>>>>,
    controls: Controls<ThreadSleeper>,
}

fn lock<T>(m: &Mutex<T>) -> MutexGuard<'_, T> {
    m.lock().unwrap_or_else(PoisonError::into_inner)
}

fn storage(path: &Path, e: impl std::fmt::Display) -> CoreError {
    CoreError::Storage(format!("{}: {e}", path.display()))
}

#[uniffi::export]
impl Core {
    /// Opens the database at `db_path` and the thumbnail cache at `cache_dir`, creating both when they are missing.
    ///
    /// `dataset_dir` holds `manifest.json`, `images/<id>.jpg` and `reader/`. An empty database is seeded from the
    /// manifest; one seeded from another manifest is refused.
    #[uniffi::constructor]
    pub fn open(db_path: String, dataset_dir: String, cache_dir: String) -> Result<Arc<Self>> {
        let (db_path, dataset_dir) = (PathBuf::from(db_path), PathBuf::from(dataset_dir));
        let cache_dir = PathBuf::from(cache_dir);
        if let Some(parent) = db_path.parent() {
            std::fs::create_dir_all(parent).map_err(|e| storage(parent, e))?;
        }
        let mut db = Db::open(&db_path).map_err(|e| storage(&db_path, e))?;
        let manifest = dataset_dir.join("manifest.json");
        lab_core::seed(&mut db, &manifest).map_err(|e| match CoreError::from(e) {
            CoreError::Dataset(reason) => {
                CoreError::Dataset(format!("{}: {reason}", manifest.display()))
            }
            other => other,
        })?;
        let cache = Cache::open(&cache_dir, CACHE_CAP).map_err(|e| storage(&cache_dir, e))?;
        Ok(Arc::new(Self {
            db: Mutex::new(db),
            dataset_dir,
            cache,
            chapters: Mutex::new(None),
            controls: Controls::new(ThreadSleeper),
        }))
    }

    /// Up to `limit` photos from display position `offset`.
    pub fn catalogue_page(&self, offset: u32, limit: u32) -> Result<Vec<Photo>> {
        photos::page(&lock(&self.db), offset.into(), limit.into())?
            .into_iter()
            .map(Photo::try_from)
            .collect()
    }

    /// Number of photos.
    pub fn catalogue_count(&self) -> Result<u32> {
        narrow(photos::count(&lock(&self.db))?)
    }

    /// The photo with id `id`.
    pub fn photo(&self, id: String) -> Result<Photo> {
        photos::get(&lock(&self.db), &id)?.try_into()
    }

    /// The JPEG file of photo `id` whose longer edge is at most `pixel_size` device pixels (never upscaled). A miss
    /// decodes on the calling thread, so call it off the main thread.
    pub fn thumb_path(&self, id: String, pixel_size: u32) -> Result<String> {
        // The database lock ends with this statement: decodes run in parallel.
        let sha256 = photos::get(&lock(&self.db), &id)?.sha256;
        let source = dataset::local_path(&self.dataset_dir.join("images"), &id);
        let path = self
            .cache
            .thumb_path(&sha256, pixel_size, || std::fs::read(&source))?;
        path.into_os_string()
            .into_string()
            .map_err(|p| CoreError::Storage(format!("{} is not UTF-8", p.display())))
    }

    /// The board's columns, left to right.
    pub fn columns(&self) -> Result<Vec<Column>> {
        board::columns(&lock(&self.db))?
            .into_iter()
            .map(Column::try_from)
            .collect()
    }

    /// The cards of a column, top to bottom; empty for a column that does not exist.
    pub fn cards(&self, column_id: u32) -> Result<Vec<Card>> {
        board::cards(&lock(&self.db), column_id.into())?
            .into_iter()
            .map(Card::try_from)
            .collect()
    }

    /// Moves a card to `to_position` of `to_column` (clamped to the end), within or across columns.
    pub fn move_card(&self, id: u32, to_column: u32, to_position: u32) -> Result<()> {
        Ok(board::move_card(
            &mut lock(&self.db),
            id.into(),
            to_column.into(),
            to_position as usize,
        )?)
    }

    /// Changes a card's title.
    pub fn rename_card(&self, id: u32, title: String) -> Result<()> {
        Ok(board::rename_card(&mut lock(&self.db), id.into(), &title)?)
    }

    /// Inserts a copy of a card right below it and returns the copy's id.
    pub fn duplicate_card(&self, id: u32) -> Result<u32> {
        narrow(board::duplicate_card(&mut lock(&self.db), id.into())?)
    }

    /// Deletes a card.
    pub fn delete_card(&self, id: u32) -> Result<()> {
        Ok(board::delete_card(&mut lock(&self.db), id.into())?)
    }

    /// Sets a card's estimate to 0 to 13, or clears it.
    pub fn set_card_estimate(&self, id: u32, estimate: Option<u8>) -> Result<()> {
        Ok(board::set_estimate(
            &mut lock(&self.db),
            id.into(),
            estimate,
        )?)
    }

    /// Sets a card's due date to a calendar day `YYYY-MM-DD`, or clears it.
    pub fn set_card_due(&self, id: u32, due: Option<String>) -> Result<()> {
        Ok(board::set_card_due(
            &mut lock(&self.db),
            id.into(),
            due.as_deref(),
        )?)
    }

    /// Reverts the latest board edit still applied; `false` when there is none. The history survives a restart.
    pub fn undo(&self) -> Result<bool> {
        Ok(board::undo(&mut lock(&self.db))?)
    }

    /// Re-applies the board edit undo reverted last; `false` when there is none.
    pub fn redo(&self) -> Result<bool> {
        Ok(board::redo(&mut lock(&self.db))?)
    }

    /// The reader's chapters in book order, without their text.
    pub fn reader_chapters(&self) -> Result<Vec<ChapterInfo>> {
        self.corpus()?.iter().map(ChapterInfo::try_from).collect()
    }

    /// The chapter at `index` of `reader_chapters`.
    pub fn reader_chapter(&self, index: u32) -> Result<Chapter> {
        let corpus = self.corpus()?;
        let chapter = corpus
            .get(index as usize)
            .ok_or_else(|| CoreError::NotFound(format!("chapter {index}")))?;
        Ok(Chapter {
            title: chapter.title.clone(),
            text: chapter.text.clone(),
        })
    }

    /// The daily points of the reader's chart.
    pub fn reader_series(&self) -> Result<Vec<SeriesPoint>> {
        Ok(reader::series(&self.dataset_dir.join("reader"))?
            .into_iter()
            .map(|p| SeriesPoint {
                date: p.date,
                value: p.value,
            })
            .collect())
    }

    /// Turns one positive control on (`--lab-control`), or all of them off.
    pub fn set_control(&self, control: Option<Control>) {
        self.controls.set(control);
    }

    /// Call once per frame on the UI thread. With the stall control on, every 60th call blocks for 40 ms and returns
    /// `true`; otherwise it returns `false` at once.
    pub fn stall_tick(&self) -> bool {
        self.controls.stall_tick()
    }

    /// Call before reacting to an input. With the input-delay control on it blocks for 50 ms and returns `true`;
    /// otherwise it returns `false` at once.
    pub fn input_delay(&self) -> bool {
        self.controls.input_delay()
    }

    /// Emits the signpost `lab.ready`: the first frame of `screen` with its content is on screen.
    pub fn signpost_ready(&self, screen: Screen) {
        signpost::ready(screen);
    }

    /// Emits the signpost `lab.presented`: the frame with the reaction to the last input is on screen.
    pub fn signpost_presented(&self) {
        signpost::presented();
    }
}

impl Core {
    fn corpus(&self) -> Result<Arc<Vec<reader::Chapter>>> {
        let mut chapters = lock(&self.chapters);
        if let Some(corpus) = &*chapters {
            return Ok(Arc::clone(corpus));
        }
        let corpus = Arc::new(reader::chapters(&self.dataset_dir.join("reader"))?);
        *chapters = Some(Arc::clone(&corpus));
        Ok(corpus)
    }
}
