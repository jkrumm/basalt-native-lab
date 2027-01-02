//! All of `lab-core`, `imageio` and `theme` as the Exact arm calls them, with the names of `core/ffi`'s surface. The
//! Exact provider (`../rust/lib.rs`) only converts to the types of `module.contract`.
//!
//! Contract sends every number as an `f64`: [`whole`] turns one into the `i64` the methods check. Every error is the
//! core's message.

mod board_page;
mod pool;
mod text;
mod theme_sets;
mod window;

use std::collections::HashMap;
use std::fmt::Display;
use std::path::{Path, PathBuf};
use std::sync::atomic::{AtomicU64, Ordering};
use std::sync::{Arc, Mutex, MutexGuard, OnceLock, PoisonError};

use imageio::cache::Cache;
use lab_core::{Db, board, dataset, photos, reader};

pub use board_page::{ColumnCards, PaletteHit};
pub use lab_core::board::{Card, Column};
pub use lab_core::photos::Photo;
pub use lab_core::reader::{Chapter, SeriesPoint};
pub use pool::Pool;
pub use text::{Block, Found, Hit, Kind, Piece, Section, Span, blocks, find, sections};
pub use theme_sets::{AccentPreset, AccentSet, Easing, Measure, Role, ThemeSet, accents, sets};
pub use window::{Thumbnail, Window};

/// The thumbnail cache's cap: 1 GiB, as the lab sets it for every arm.
const CACHE_CAP: u64 = 1 << 30;

/// Where the arm's data and the dataset are.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Paths {
    /// The module's own folder: the database and the reader's corpus.
    pub data: PathBuf,
    /// The thumbnail cache. An Exact `image` reads the app's files only under `app:/data/`, the folder `data` beside the
    /// modules' folder, so the cache lies there and not in `data` above.
    pub thumbs: PathBuf,
    /// The dataset's `manifest.json`.
    pub manifest: PathBuf,
    /// The dataset's `<id>.jpg` files.
    pub images: PathBuf,
}

impl Paths {
    /// The dataset folder is the one above lab-core's images folder (`LAB_DATASET_DIR`, else `BASALT_LAB_HOME`, else
    /// `~/BasaltLab`). A simulator app's `HOME` is its own container, so there the host's is `SIMULATOR_HOST_HOME`.
    pub fn new(data: &Path) -> Self {
        let overridden =
            std::env::var_os("LAB_DATASET_DIR").or_else(|| std::env::var_os("BASALT_LAB_HOME"));
        let images = match std::env::var_os("SIMULATOR_HOST_HOME") {
            Some(home) if overridden.is_none() => {
                PathBuf::from(home).join("BasaltLab/dataset/images")
            }
            _ => dataset::default_dir(),
        };
        // `data` is `<app support>/modules/lab`.
        let support = data.ancestors().nth(2).unwrap_or(data);
        Self {
            data: data.to_owned(),
            thumbs: support.join("data/thumbs"),
            manifest: images.with_file_name("manifest.json"),
            images,
        }
    }
}

/// A chapter of the reader, without its text.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ChapterInfo {
    /// File name; the names sort in book order.
    pub file: String,
    /// Text of the first heading.
    pub title: String,
    /// Words by the `wc -w` rule.
    pub words: usize,
}

/// The open lab. Every method may be called from any thread.
pub struct Lab {
    db: Mutex<Db>,
    images: PathBuf,
    reader: PathBuf,
    thumbs: PathBuf,
    cache: Cache,
    /// The names `thumb_path` has answered, by id and size.
    names: Mutex<HashMap<(String, i64), String>>,
    /// Read on first use and kept: the corpus never changes under a running app.
    chapters: OnceLock<Vec<reader::Chapter>>,
    /// The corpus as the Reader draws it, made on first use.
    sections: OnceLock<Vec<Section>>,
    /// Moves with every change of the board.
    revision: AtomicU64,
}

fn message(e: impl Display) -> String {
    e.to_string()
}

fn at(path: &Path) -> impl Fn(&dyn Display) -> String {
    move |e| format!("{}: {e}", path.display())
}

/// A number of Contract's as the whole number it stands for; a fraction, an infinity or NaN is refused.
pub fn whole(value: f64) -> Result<i64, String> {
    // 2^53, Contract's limit for an exact integer.
    if value.fract() == 0.0 && value.abs() <= 9_007_199_254_740_992.0 {
        Ok(value as i64)
    } else {
        Err(format!("{value} is not a whole number"))
    }
}

fn natural<T: TryFrom<i64>>(value: i64) -> Result<T, String> {
    T::try_from(value).map_err(|_| format!("{value} is out of range"))
}

impl Lab {
    /// Opens the database and the thumbnail cache, creating both when they are missing. An empty database is seeded from
    /// the manifest; one seeded from another manifest is refused.
    pub fn open(paths: &Paths) -> Result<Arc<Self>, String> {
        std::fs::create_dir_all(&paths.data).map_err(|e| at(&paths.data)(&e))?;
        let file = paths.data.join("lab.sqlite");
        let mut db = Db::open(&file).map_err(|e| at(&file)(&e))?;
        lab_core::seed(&mut db, &paths.manifest).map_err(|e| at(&paths.manifest)(&e))?;
        let cache = Cache::open(&paths.thumbs, CACHE_CAP).map_err(|e| at(&paths.thumbs)(&e))?;
        let reader = paths.data.join("reader");
        lab_corpus::write(&reader).map_err(|e| at(&reader)(&e))?;
        Ok(Arc::new(Self {
            db: Mutex::new(db),
            images: paths.images.clone(),
            reader,
            thumbs: paths.thumbs.clone(),
            cache,
            names: Mutex::default(),
            chapters: OnceLock::new(),
            sections: OnceLock::new(),
            revision: AtomicU64::new(0),
        }))
    }

    fn db(&self) -> MutexGuard<'_, Db> {
        self.db.lock().unwrap_or_else(PoisonError::into_inner)
    }

    /// One write of the board: a success moves the revision.
    fn change<T>(&self, write: impl FnOnce(&mut Db) -> Result<T, String>) -> Result<T, String> {
        let done = write(&mut self.db())?;
        self.revision.fetch_add(1, Ordering::Release);
        Ok(done)
    }

    /// Up to `limit` photos from display position `offset`.
    pub fn catalogue_page(&self, offset: i64, limit: i64) -> Result<Vec<Photo>, String> {
        photos::page(&self.db(), natural(offset)?, natural(limit)?).map_err(message)
    }

    /// Number of photos.
    pub fn catalogue_count(&self) -> Result<u64, String> {
        photos::count(&self.db()).map_err(message)
    }

    /// The photo with id `id`.
    pub fn photo(&self, id: &str) -> Result<Photo, String> {
        photos::get(&self.db(), id).map_err(message)
    }

    /// The JPEG file of photo `id` whose longer edge is at most `pixel_size` device pixels (never upscaled), as the
    /// `app:/data/` name an `image` takes. A miss decodes on the calling thread: call it on a [`Pool`].
    pub fn thumb_path(&self, id: &str, pixel_size: i64) -> Result<String, String> {
        // The database lock ends with this statement: decodes run in parallel.
        let sha256 = photos::get(&self.db(), id).map_err(message)?.sha256;
        let source = dataset::local_path(&self.images, id);
        let path = self
            .cache
            .thumb_path(&sha256, natural(pixel_size)?, || std::fs::read(&source))
            .map_err(message)?;
        let name = path
            .strip_prefix(&self.thumbs)
            .ok()
            .and_then(Path::to_str)
            .map(|name| format!("app:/data/thumbs/{name}"))
            .ok_or_else(|| format!("{} is no name under app:/data/", path.display()))?;
        self.names()
            .insert((id.to_owned(), pixel_size), name.clone());
        Ok(name)
    }

    fn names(&self) -> MutexGuard<'_, HashMap<(String, i64), String>> {
        self.names.lock().unwrap_or_else(PoisonError::into_inner)
    }

    /// The name `thumb_path` gave before, while the cache still holds its file.
    fn named(&self, id: &str, pixel_size: i64) -> Option<String> {
        let name = self.names().get(&(id.to_owned(), pixel_size)).cloned()?;
        let file = self.thumbs.join(name.strip_prefix("app:/data/thumbs/")?);
        file.is_file().then_some(name)
    }

    /// The board's columns, left to right.
    pub fn columns(&self) -> Result<Vec<Column>, String> {
        board::columns(&self.db()).map_err(message)
    }

    /// The cards of a column, top to bottom; empty for a column that does not exist.
    pub fn cards(&self, column_id: i64) -> Result<Vec<Card>, String> {
        board::cards(&self.db(), column_id).map_err(message)
    }

    /// Moves a card to `to_position` of `to_column` (clamped to the end), within or across columns.
    pub fn move_card(&self, id: i64, to_column: i64, to_position: i64) -> Result<(), String> {
        let to_position = natural(to_position)?;
        self.change(|db| board::move_card(db, id, to_column, to_position).map_err(message))
    }

    /// Changes a card's title.
    pub fn rename_card(&self, id: i64, title: &str) -> Result<(), String> {
        self.change(|db| board::rename_card(db, id, title).map_err(message))
    }

    /// Inserts a copy of a card right below it and returns the copy's id.
    pub fn duplicate_card(&self, id: i64) -> Result<i64, String> {
        self.change(|db| board::duplicate_card(db, id).map_err(message))
    }

    /// Deletes a card.
    pub fn delete_card(&self, id: i64) -> Result<(), String> {
        self.change(|db| board::delete_card(db, id).map_err(message))
    }

    /// Sets a card's estimate to 0 to 13; a negative number clears it (Exact's iPhone host takes no optional argument).
    pub fn set_card_estimate(&self, id: i64, estimate: i64) -> Result<(), String> {
        let estimate = (estimate >= 0).then(|| natural(estimate)).transpose()?;
        self.change(|db| board::set_estimate(db, id, estimate).map_err(message))
    }

    /// Reverts the latest board edit still applied; `false` when there is none. The history survives a restart.
    pub fn undo(&self) -> Result<bool, String> {
        self.change(|db| board::undo(db).map_err(message))
    }

    /// Re-applies the board edit undo reverted last; `false` when there is none.
    pub fn redo(&self) -> Result<bool, String> {
        self.change(|db| board::redo(db).map_err(message))
    }

    fn corpus(&self) -> Result<&[reader::Chapter], String> {
        if let Some(corpus) = self.chapters.get() {
            return Ok(corpus);
        }
        let corpus = reader::chapters(&self.reader).map_err(message)?;
        Ok(self.chapters.get_or_init(|| corpus))
    }

    /// The reader's chapters in book order, without their text.
    pub fn reader_chapters(&self) -> Result<Vec<ChapterInfo>, String> {
        Ok(self
            .corpus()?
            .iter()
            .map(|c| ChapterInfo {
                file: c.file.clone(),
                title: c.title.clone(),
                words: c.words,
            })
            .collect())
    }

    /// The chapter at `index` of [`Lab::reader_chapters`].
    pub fn reader_chapter(&self, index: i64) -> Result<Chapter, String> {
        self.corpus()?
            .get(natural::<usize>(index)?)
            .cloned()
            .ok_or_else(|| format!("chapter {index} not found"))
    }

    /// The whole corpus as the Reader draws it.
    pub fn reader_document(&self) -> Result<&[Section], String> {
        if let Some(sections) = self.sections.get() {
            return Ok(sections);
        }
        let made = text::sections(self.corpus()?.iter().map(|c| c.text.as_str()));
        Ok(self.sections.get_or_init(|| made))
    }

    /// Match `index` of `query` in [`Lab::reader_document`], ignoring case; `index` wraps at both ends.
    pub fn reader_find(&self, query: &str, index: i64) -> Result<Found, String> {
        Ok(text::find(self.reader_document()?, query, index))
    }

    /// The daily points of the reader's chart.
    pub fn reader_series(&self) -> Result<Vec<SeriesPoint>, String> {
        reader::series(&self.reader).map_err(message)
    }
}
