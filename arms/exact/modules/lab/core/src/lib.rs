//! All of `lab-core`, `imageio` and `theme` as the Exact arm calls them, with the names of `core/ffi`'s surface. The
//! Exact provider (`../rust/lib.rs`) only converts to the types of `module.contract`.
//!
//! Contract sends every number as an `f64`: [`whole`] turns one into the `i64` the methods check. Every error is the
//! core's message.

mod pool;
mod theme_sets;

use std::fmt::Display;
use std::path::{Path, PathBuf};
use std::sync::{Arc, Mutex, MutexGuard, OnceLock, PoisonError};

use imageio::cache::Cache;
use lab_core::{Db, board, dataset, photos, reader};

pub use lab_core::board::{Card, Column};
pub use lab_core::photos::Photo;
pub use lab_core::reader::{Chapter, SeriesPoint};
pub use pool::Pool;
pub use theme_sets::{AccentPreset, AccentSet, Easing, Measure, Role, ThemeSet, accents, sets};

/// The thumbnail cache's cap: 1 GiB, as the lab sets it for every arm.
const CACHE_CAP: u64 = 1 << 30;

/// Where the arm's data and the dataset are.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Paths {
    /// The module's own folder: the database, the thumbnails and the reader's corpus.
    pub data: PathBuf,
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
        Self {
            data: data.to_owned(),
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
    cache: Cache,
    /// Read on first use and kept: the corpus never changes under a running app.
    chapters: OnceLock<Vec<reader::Chapter>>,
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
        let thumbs = paths.data.join("thumbs");
        let cache = Cache::open(&thumbs, CACHE_CAP).map_err(|e| at(&thumbs)(&e))?;
        let reader = paths.data.join("reader");
        lab_corpus::write(&reader).map_err(|e| at(&reader)(&e))?;
        Ok(Arc::new(Self {
            db: Mutex::new(db),
            images: paths.images.clone(),
            reader,
            cache,
            chapters: OnceLock::new(),
        }))
    }

    fn db(&self) -> MutexGuard<'_, Db> {
        self.db.lock().unwrap_or_else(PoisonError::into_inner)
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

    /// The JPEG file of photo `id` whose longer edge is at most `pixel_size` device pixels (never upscaled). A miss
    /// decodes on the calling thread: call it on a [`Pool`].
    pub fn thumb_path(&self, id: &str, pixel_size: i64) -> Result<String, String> {
        // The database lock ends with this statement: decodes run in parallel.
        let sha256 = photos::get(&self.db(), id).map_err(message)?.sha256;
        let source = dataset::local_path(&self.images, id);
        let path = self
            .cache
            .thumb_path(&sha256, natural(pixel_size)?, || std::fs::read(&source))
            .map_err(message)?;
        path.into_os_string()
            .into_string()
            .map_err(|p| format!("{} is not UTF-8", p.display()))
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
        board::move_card(&mut self.db(), id, to_column, natural(to_position)?).map_err(message)
    }

    /// Changes a card's title.
    pub fn rename_card(&self, id: i64, title: &str) -> Result<(), String> {
        board::rename_card(&mut self.db(), id, title).map_err(message)
    }

    /// Inserts a copy of a card right below it and returns the copy's id.
    pub fn duplicate_card(&self, id: i64) -> Result<i64, String> {
        board::duplicate_card(&mut self.db(), id).map_err(message)
    }

    /// Deletes a card.
    pub fn delete_card(&self, id: i64) -> Result<(), String> {
        board::delete_card(&mut self.db(), id).map_err(message)
    }

    /// Sets a card's estimate to 0 to 13; a negative number clears it (Exact's iPhone host takes no optional argument).
    pub fn set_card_estimate(&self, id: i64, estimate: i64) -> Result<(), String> {
        let estimate = (estimate >= 0).then(|| natural(estimate)).transpose()?;
        board::set_estimate(&mut self.db(), id, estimate).map_err(message)
    }

    /// Reverts the latest board edit still applied; `false` when there is none. The history survives a restart.
    pub fn undo(&self) -> Result<bool, String> {
        board::undo(&mut self.db()).map_err(message)
    }

    /// Re-applies the board edit undo reverted last; `false` when there is none.
    pub fn redo(&self) -> Result<bool, String> {
        board::redo(&mut self.db()).map_err(message)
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

    /// The daily points of the reader's chart.
    pub fn reader_series(&self) -> Result<Vec<SeriesPoint>, String> {
        reader::series(&self.reader).map_err(message)
    }
}
