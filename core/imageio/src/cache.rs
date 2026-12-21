//! A disk cache of JPEG thumbnails that hands out file paths.
//!
//! The caller's content hash is the key, so a hit never reads the source: [`Cache::thumb_path`] only calls its `load`
//! closure on a miss. A thumbnail lives at `<dir>/<aa>/<key>-<edge>.jpg` (`aa` the first two characters of the key),
//! is written under a temporary name and renamed into place, and is decoded by one thread at a time per key. When the
//! files add up to more than the cap, the ones with the oldest modification time are deleted first.

use crate::{Rgb8Image, thumbnail};
use std::collections::HashMap;
use std::fs;
use std::io;
use std::path::{Path, PathBuf};
use std::sync::atomic::{AtomicU64, Ordering};
use std::sync::{Arc, Mutex, MutexGuard, PoisonError};
use std::time::SystemTime;

/// JPEG quality of a cached thumbnail.
const QUALITY: u8 = 85;

/// Why a thumbnail could not be produced or stored.
#[derive(Debug, thiserror::Error)]
pub enum CacheError {
    /// The key is not usable in a file name: at least two characters of `[A-Za-z0-9_-]`.
    #[error("invalid cache key {0:?}")]
    BadKey(String),
    /// `edge` was zero.
    #[error("edge must be at least 1")]
    ZeroEdge,
    /// The caller's `load` closure failed.
    #[error("could not load the source image: {0}")]
    Load(io::Error),
    /// The source bytes could not be turned into a thumbnail.
    #[error(transparent)]
    Image(#[from] crate::Error),
    /// The cache directory could not be read or written.
    #[error("cache directory: {0}")]
    Io(#[from] io::Error),
}

/// A thumbnail cache rooted at one directory. Safe to share across threads.
#[derive(Debug)]
pub struct Cache {
    dir: PathBuf,
    cap_bytes: u64,
    /// Bytes of thumbnails on disk as this cache knows them; rebuilt by every eviction scan.
    used: AtomicU64,
    /// One lock per key being decoded, so concurrent callers of one key decode once.
    inflight: Mutex<HashMap<String, Arc<Mutex<()>>>>,
    /// Serialises eviction scans and `wipe`.
    sweep: Mutex<()>,
}

impl Cache {
    /// Opens (creating it) the cache at `dir`, holding at most about `cap_bytes` of thumbnails. Temporary files a
    /// crashed run left behind are removed.
    pub fn open(dir: impl Into<PathBuf>, cap_bytes: u64) -> Result<Self, CacheError> {
        let dir = dir.into();
        fs::create_dir_all(&dir)?;
        let cache = Cache {
            dir,
            cap_bytes,
            used: AtomicU64::new(0),
            inflight: Mutex::new(HashMap::new()),
            sweep: Mutex::new(()),
        };
        let files = cache.scan(true)?;
        cache
            .used
            .store(files.iter().map(|f| f.len).sum(), Ordering::Relaxed);
        Ok(cache)
    }

    /// The path of the thumbnail of `key` whose longer edge is at most `edge`, writing it first on a miss.
    ///
    /// `key` is the caller's content hash. `load` returns the source bytes and runs only on a miss, in at most one
    /// thread per key at a time; a caller that waited for another's decode gets the file it wrote.
    pub fn thumb_path(
        &self,
        key: &str,
        edge: u32,
        load: impl FnOnce() -> io::Result<Vec<u8>>,
    ) -> Result<PathBuf, CacheError> {
        if key.len() < 2
            || !key
                .bytes()
                .all(|b| b.is_ascii_alphanumeric() || b == b'-' || b == b'_')
        {
            return Err(CacheError::BadKey(key.to_owned()));
        }
        if edge == 0 {
            return Err(CacheError::ZeroEdge);
        }
        let path = self.dir.join(&key[..2]).join(format!("{key}-{edge}.jpg"));
        if path.is_file() {
            return Ok(path);
        }

        let lock = self.key_lock(key);
        let result = {
            let _decoding = lock_ignoring_poison(&lock);
            if path.is_file() {
                Ok(false)
            } else {
                self.write_thumb(&path, edge, load).map(|()| true)
            }
        };
        self.release_key(key, lock);

        if result? && self.used.load(Ordering::Relaxed) > self.cap_bytes {
            self.evict(&path)?;
        }
        Ok(path)
    }

    /// Deletes every cached thumbnail.
    pub fn wipe(&self) -> Result<(), CacheError> {
        let _sweep = lock_ignoring_poison(&self.sweep);
        for entry in fs::read_dir(&self.dir)? {
            let path = entry?.path();
            if path.is_dir() {
                fs::remove_dir_all(&path)?;
            } else {
                fs::remove_file(&path)?;
            }
        }
        self.used.store(0, Ordering::Relaxed);
        Ok(())
    }

    /// Bytes of thumbnails on disk, as the cache last counted them.
    pub fn used_bytes(&self) -> u64 {
        self.used.load(Ordering::Relaxed)
    }

    fn write_thumb(
        &self,
        path: &Path,
        edge: u32,
        load: impl FnOnce() -> io::Result<Vec<u8>>,
    ) -> Result<(), CacheError> {
        let source = load().map_err(CacheError::Load)?;
        let jpeg = encode(&thumbnail(&source, edge)?)?;
        drop(source);

        let parent = path.parent().unwrap_or(&self.dir);
        fs::create_dir_all(parent)?;
        static TEMP: AtomicU64 = AtomicU64::new(0);
        let temp = parent.join(format!(
            ".{}.{}.{}.tmp",
            path.file_stem().and_then(|s| s.to_str()).unwrap_or("thumb"),
            std::process::id(),
            TEMP.fetch_add(1, Ordering::Relaxed)
        ));
        let stored = fs::write(&temp, &jpeg).and_then(|()| fs::rename(&temp, path));
        if let Err(e) = stored {
            let _ = fs::remove_file(&temp);
            return Err(e.into());
        }
        self.used.fetch_add(jpeg.len() as u64, Ordering::Relaxed);
        Ok(())
    }

    fn key_lock(&self, key: &str) -> Arc<Mutex<()>> {
        let mut map = lock_ignoring_poison(&self.inflight);
        Arc::clone(map.entry(key.to_owned()).or_default())
    }

    /// Drops the map entry of `key` when no other caller holds its lock.
    fn release_key(&self, key: &str, lock: Arc<Mutex<()>>) {
        let mut map = lock_ignoring_poison(&self.inflight);
        // The map's reference and this caller's: nobody else is waiting.
        if Arc::strong_count(&lock) == 2 {
            map.remove(key);
        }
    }

    /// Deletes the oldest thumbnails until the cache is down to 90 % of its cap, so a full cache is scanned once per
    /// batch of writes and not on every miss; never deletes the one just written (`keep`).
    fn evict(&self, keep: &Path) -> Result<(), CacheError> {
        let _sweep = lock_ignoring_poison(&self.sweep);
        if self.used.load(Ordering::Relaxed) <= self.cap_bytes {
            // Another caller swept while this one waited for the lock.
            return Ok(());
        }
        let low_water = self.cap_bytes / 10 * 9;
        let mut files = self.scan(false)?;
        let mut total: u64 = files.iter().map(|f| f.len).sum();
        files.sort_by_key(|f| f.modified);
        for file in files {
            if total <= low_water {
                break;
            }
            if file.path == keep {
                continue;
            }
            match fs::remove_file(&file.path) {
                Ok(()) => total -= file.len,
                Err(e) if e.kind() == io::ErrorKind::NotFound => total -= file.len,
                Err(e) => return Err(e.into()),
            }
        }
        self.used.store(total, Ordering::Relaxed);
        Ok(())
    }

    /// Every thumbnail file under the cache directory; `purge_temp` also deletes leftover temporary files.
    fn scan(&self, purge_temp: bool) -> Result<Vec<Stored>, CacheError> {
        let mut files = Vec::new();
        for shard in fs::read_dir(&self.dir)? {
            let shard = shard?.path();
            if !shard.is_dir() {
                continue;
            }
            for entry in fs::read_dir(&shard)? {
                let entry = entry?;
                let path = entry.path();
                let name = entry.file_name();
                let name = name.to_string_lossy();
                if name.ends_with(".tmp") {
                    if purge_temp {
                        let _ = fs::remove_file(&path);
                    }
                    continue;
                }
                if !name.ends_with(".jpg") {
                    continue;
                }
                let meta = match entry.metadata() {
                    Ok(meta) => meta,
                    Err(e) if e.kind() == io::ErrorKind::NotFound => continue,
                    Err(e) => return Err(e.into()),
                };
                files.push(Stored {
                    path,
                    len: meta.len(),
                    modified: meta.modified().unwrap_or(SystemTime::UNIX_EPOCH),
                });
            }
        }
        Ok(files)
    }
}

struct Stored {
    path: PathBuf,
    len: u64,
    modified: SystemTime,
}

/// A poisoned lock only means another thread panicked mid-decode; the data it guards is `()` or a map of locks.
fn lock_ignoring_poison<T>(m: &Mutex<T>) -> MutexGuard<'_, T> {
    m.lock().unwrap_or_else(PoisonError::into_inner)
}

fn encode(img: &Rgb8Image) -> Result<Vec<u8>, CacheError> {
    let mut out = Vec::new();
    image::codecs::jpeg::JpegEncoder::new_with_quality(&mut out, QUALITY)
        .encode(
            &img.rgb,
            img.width,
            img.height,
            image::ExtendedColorType::Rgb8,
        )
        .map_err(|e| io::Error::other(e.to_string()))?;
    Ok(out)
}
