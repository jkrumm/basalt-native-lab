//! The open lab: its database, its dataset directory and its thumbnail cache, shared by the modules.

use std::fmt::Display;
use std::path::PathBuf;
use std::sync::{Arc, Mutex, MutexGuard, OnceLock, PoisonError, RwLock};

use imageio::cache::Cache;
use lab_core::{Db, reader};
use nsh_core::prelude::*;

use crate::port::{Counts, Paths};

/// The thumbnail cache's cap: 1 GiB, as the lab sets it for every arm.
const CACHE_CAP: u64 = 1 << 30;

/// The lab `Lab.launch` opened.
static OPEN: RwLock<Option<Arc<Open>>> = RwLock::new(None);

pub(crate) struct Open {
    pub db: Mutex<Db>,
    pub images: PathBuf,
    /// The reader's corpus.
    pub reader: PathBuf,
    pub cache: Cache,
    /// Read on first use and kept: the corpus is about 300 KB and never changes under a running app.
    pub chapters: OnceLock<Vec<reader::Chapter>>,
}

pub(crate) fn lock<T>(m: &Mutex<T>) -> MutexGuard<'_, T> {
    m.lock().unwrap_or_else(PoisonError::into_inner)
}

/// The core's message, as TSX gets it.
pub(crate) fn message(e: impl Display) -> String {
    e.to_string()
}

pub(crate) fn narrow<T: TryInto<u32> + Copy + Display>(value: T) -> Result<u32, String> {
    value
        .try_into()
        .map_err(|_| format!("{value} does not fit 32 bits"))
}

impl Open {
    /// Opens the database and the thumbnail cache in `paths.data`, creating both when they are missing. An empty database
    /// is seeded from the manifest; one seeded from another manifest is refused, as is a dataset without one.
    pub fn new(paths: &Paths) -> Result<Self, String> {
        let at = |path: &PathBuf, e: &dyn Display| format!("{}: {e}", path.display());
        std::fs::create_dir_all(&paths.data).map_err(|e| at(&paths.data, &e))?;
        let file = paths.data.join("lab.db");
        let mut db = Db::open(&file).map_err(|e| at(&file, &e))?;
        let manifest = paths.dataset.join("manifest.json");
        lab_core::seed(&mut db, &manifest).map_err(|e| at(&manifest, &e))?;
        let thumbs = paths.data.join("thumbs");
        let cache = Cache::open(&thumbs, CACHE_CAP).map_err(|e| at(&thumbs, &e))?;
        Ok(Self {
            db: Mutex::new(db),
            images: paths.images.clone(),
            reader: crate::reader::corpus_dir(&paths.dataset),
            cache,
            chapters: OnceLock::new(),
        })
    }

    fn counts(&self) -> Result<Counts, String> {
        let db = self.db();
        Ok(Counts {
            photos: narrow(lab_core::photos::count(&db).map_err(message)?)?,
            cards: narrow(lab_core::board::count_cards(&db).map_err(message)?)?,
        })
    }

    pub fn db(&self) -> MutexGuard<'_, Db> {
        lock(&self.db)
    }
}

/// Runs `f` on a worker thread: never nsh's engine thread, never the main thread.
pub(crate) async fn worker<T: Send + 'static>(
    f: impl FnOnce() -> Result<T, String> + Send + 'static,
) -> Result<T, String> {
    blocking(f).await.map_err(message)?
}

pub(crate) fn current() -> Result<Arc<Open>, String> {
    OPEN.read()
        .unwrap_or_else(PoisonError::into_inner)
        .clone()
        .ok_or_else(|| "the lab is not open: Lab.launch opens it".to_owned())
}

/// [`worker`] with the open library.
pub(crate) async fn with_open<T: Send + 'static>(
    f: impl FnOnce(&Open) -> Result<T, String> + Send + 'static,
) -> Result<T, String> {
    let open = current()?;
    worker(move || f(&open)).await
}

/// Opens the lab for the other modules and counts it: the one place that opens and seeds the database.
pub(crate) fn open(paths: &Paths) -> Result<Counts, String> {
    let open = Open::new(paths)?;
    let counts = open.counts()?;
    *OPEN.write().unwrap_or_else(PoisonError::into_inner) = Some(Arc::new(open));
    Ok(counts)
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::port;
    use std::path::Path;

    #[test]
    fn the_lab_opens_with_the_datasets_counts_and_not_without_a_manifest() {
        let dir = tempfile::tempdir().unwrap();
        let images = Path::new(env!("CARGO_MANIFEST_DIR")).join("../../../../dataset/images");
        let lab = Open::new(&port::paths(dir.path(), "nsh", Some(images), None)).unwrap();
        let counts = lab.counts().unwrap();
        assert_eq!((counts.photos, counts.cards), (10_000, 800));
        assert!(Open::new(&port::paths(&dir.path().join("bare"), "nsh", None, None)).is_err());
    }
}

#[cfg(test)]
pub(crate) mod fixture {
    //! A temporary database over a generated dataset of five photos and the repo's reader corpus.

    use super::Open;
    use crate::port;
    use std::path::Path;
    use tempfile::TempDir;

    pub const IDS: [&str; 5] = ["p0", "p1", "p2", "p3", "p4"];

    pub fn write_dataset(dir: &Path) {
        std::fs::create_dir_all(dir.join("images")).unwrap();
        let images: Vec<String> = (0u8..)
            .zip(IDS)
            .map(|(i, id)| {
                let mut bytes = Vec::new();
                image::codecs::jpeg::JpegEncoder::new(&mut bytes)
                    .encode(&[40 * i; 400 * 300 * 3], 400, 300, image::ExtendedColorType::Rgb8)
                    .unwrap();
                std::fs::write(dir.join(format!("images/{id}.jpg")), &bytes).unwrap();
                format!(
                    r#"{{"id":"{id}","url":"https://example.com/{id}.jpg","sha256":"{}","bytes":{},"author":"Author","authorUrl":"https://example.com/a","landingUrl":"https://example.com/l","licence":"https://example.com/by","title":"Photo {i}"}}"#,
                    lab_core::dataset::sha256_hex(&bytes),
                    bytes.len()
                )
            })
            .collect();
        let manifest = format!(
            r#"{{"count":5,"totalBytes":0,"images":[{}]}}"#,
            images.join(",")
        );
        std::fs::write(dir.join("manifest.json"), manifest).unwrap();
    }

    pub fn lab() -> (TempDir, Open) {
        let dir = tempfile::tempdir().unwrap();
        let dataset = dir.path().join("dataset");
        write_dataset(&dataset);
        let open = reopen(dir.path());
        (dir, open)
    }

    pub fn reopen(dir: &Path) -> Open {
        let images = dir.join("dataset/images");
        Open::new(&port::paths(dir, "nsh", Some(images), None)).unwrap()
    }
}
