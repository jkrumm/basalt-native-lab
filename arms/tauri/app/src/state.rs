//! The app's state: the core database, the thumbnail cache, the port and the live controls.

use std::{
    fs, io,
    path::{Path, PathBuf},
    sync::Mutex,
    time::Duration,
};

use imageio::cache::Cache;
use lab_core::{
    Db, board,
    controls::{self, Ballast, Sleeper, Stall},
    photos,
};

use crate::port::{Control, Port};

/// Which runtime the binary carries.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Engine {
    /// `tauri-runtime-cef`: Chromium.
    Cef,
    /// `tauri-runtime-wry`: the system WKWebView.
    Wry,
}

impl Engine {
    /// The arm id of PROTOCOL.md section 1.
    pub fn arm(self) -> &'static str {
        match self {
            Self::Cef => "tauri-cef",
            // The `full-rate` app is a second app beside the arm: its own database, and never the arm's id to a runner.
            Self::Wry if cfg!(feature = "full-rate") => "tauri-wry120",
            Self::Wry => "tauri-wry",
        }
    }
}

/// The thumbnail cache's cap: 1 GiB, as the lab sets it for every arm.
const CACHE_CAP: u64 = 1 << 30;

/// Never sleeps: the stall is the page's to hold, the core only decides when.
#[derive(Debug, Default, Clone, Copy)]
struct Decide;

impl Sleeper for Decide {
    fn sleep(&self, _: Duration) {}
}

/// The photo and card counts of the tray.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct Counts {
    /// Photos in the catalogue.
    pub photos: u64,
    /// Cards on the board.
    pub cards: u64,
}

/// Everything the commands and the image scheme share.
pub struct Lab {
    /// The runtime this binary carries.
    pub engine: Engine,
    /// What the harness asked for.
    pub port: Port,
    db: Mutex<Db>,
    /// The thumbnail cache.
    pub cache: Cache,
    /// Where the photo files are.
    pub dataset_dir: PathBuf,
    stall: Mutex<Stall<Decide>>,
    _ballast: Option<Ballast>,
}

/// The lab's home: `BASALT_LAB_HOME`, else `~/BasaltLab`.
pub fn lab_home() -> PathBuf {
    std::env::var_os("BASALT_LAB_HOME")
        .map(PathBuf::from)
        .or_else(|| std::env::var_os("HOME").map(|h| PathBuf::from(h).join("BasaltLab")))
        .unwrap_or_else(|| PathBuf::from("BasaltLab"))
}

/// The arm's own data directory: its database and its thumbnails.
pub fn data_dir(home: &Path, engine: Engine) -> PathBuf {
    home.join("arms").join(engine.arm())
}

/// The database file: `LAB_DB`, else `lab.db` in the data directory.
pub fn db_path(data: &Path) -> PathBuf {
    std::env::var_os("LAB_DB")
        .map(PathBuf::from)
        .unwrap_or_else(|| data.join("lab.db"))
}

/// The manifest beside the images, where `lab dataset fetch` puts it: beside `LAB_DATASET_DIR` when that is set, else in
/// the lab home's `dataset`.
pub fn manifest_path(home: &Path, images: Option<&Path>) -> PathBuf {
    images
        .and_then(Path::parent)
        .map(Path::to_path_buf)
        .unwrap_or_else(|| home.join("dataset"))
        .join("manifest.json")
}

/// Deletes the database (and its WAL files) and the thumbnails: `--lab-reset`.
pub fn wipe(db: &Path, thumbs: &Path) -> io::Result<()> {
    for suffix in ["", "-wal", "-shm"] {
        let mut name = db.as_os_str().to_owned();
        name.push(suffix);
        match fs::remove_file(PathBuf::from(name)) {
            Err(e) if e.kind() != io::ErrorKind::NotFound => return Err(e),
            _ => {}
        }
    }
    match fs::remove_dir_all(thumbs) {
        Err(e) if e.kind() != io::ErrorKind::NotFound => Err(e),
        _ => Ok(()),
    }
}

/// Deletes what the web engine of the bundle `identifier` keeps between launches, under `home`'s `Library`: WebKit's
/// storage and cookies, and the caches, where CEF holds its whole profile (`Caches/<id>/cef`). `--lab-reset`.
pub fn wipe_web(home: Option<impl AsRef<Path>>, identifier: &str) -> Result<(), String> {
    let home = home.ok_or("HOME is not set, the web data cannot be found")?;
    // An empty identifier would name the whole folder of every app.
    if identifier.is_empty() {
        return Err("the bundle has no identifier".into());
    }
    let library = home.as_ref().join("Library");
    let cookies = format!("{identifier}.binarycookies");
    for (folder, name) in [
        ("WebKit", identifier),
        ("Caches", identifier),
        ("HTTPStorages", identifier),
        ("HTTPStorages", cookies.as_str()),
    ] {
        let path = library.join(folder).join(name);
        let removed = if path.is_dir() {
            fs::remove_dir_all(&path)
        } else {
            fs::remove_file(&path)
        };
        match removed {
            Err(e) if e.kind() != io::ErrorKind::NotFound => {
                return Err(format!("{}: {e}", path.display()));
            }
            _ => {}
        }
    }
    Ok(())
}

impl Lab {
    /// Opens the lab for `engine` under `home`, honouring `--lab-reset`. An empty database is seeded from `LAB_MANIFEST`,
    /// else from the manifest beside the images ([`manifest_path`]); without either file the lab stays empty.
    pub fn open(engine: Engine, port: Port, home: &Path) -> Result<Self, String> {
        // The hello twin is the floor: a database of its own that stays empty, never the arm's.
        let hello = option_env!("LAB_HELLO").is_some();
        let data = if hello {
            data_dir(home, engine).join("hello")
        } else {
            data_dir(home, engine)
        };
        let thumbs = data.join("thumbs");
        let db_file = db_path(&data);
        fs::create_dir_all(&data).map_err(|e| format!("{}: {e}", data.display()))?;
        if port.reset {
            wipe(&db_file, &thumbs).map_err(|e| format!("--lab-reset: {e}"))?;
        }
        let mut db = Db::open(&db_file).map_err(|e| format!("{}: {e}", db_file.display()))?;
        let named = std::env::var_os("LAB_MANIFEST").map(PathBuf::from);
        let images = std::env::var_os("LAB_DATASET_DIR").map(PathBuf::from);
        let manifest = named
            .clone()
            .unwrap_or_else(|| manifest_path(home, images.as_deref()));
        if hello {
            // Nothing to seed.
        } else if named.is_some() || manifest.is_file() {
            lab_core::seed(&mut db, &manifest)
                .map_err(|e| format!("{}: {e}", manifest.display()))?;
        } else {
            eprintln!("lab: no {}, the catalogue stays empty", manifest.display());
        }
        let cache =
            Cache::open(&thumbs, CACHE_CAP).map_err(|e| format!("{}: {e}", thumbs.display()))?;
        Ok(Self {
            engine,
            port,
            db: Mutex::new(db),
            cache,
            dataset_dir: lab_core::dataset::default_dir(),
            stall: Mutex::new(Stall::new(Decide)),
            _ballast: (port.control == Some(Control::Ballast)).then(Ballast::new),
        })
    }

    /// Runs `f` on the database.
    pub fn with_db<T>(&self, f: impl FnOnce(&Db) -> lab_core::Result<T>) -> lab_core::Result<T> {
        let db = self
            .db
            .lock()
            .unwrap_or_else(|poisoned| poisoned.into_inner());
        f(&db)
    }

    /// Runs `f` on the database with write access.
    pub fn with_db_mut<T>(
        &self,
        f: impl FnOnce(&mut Db) -> lab_core::Result<T>,
    ) -> lab_core::Result<T> {
        let mut db = self
            .db
            .lock()
            .unwrap_or_else(|poisoned| poisoned.into_inner());
        f(&mut db)
    }

    /// The photo and card counts.
    pub fn counts(&self) -> lab_core::Result<Counts> {
        self.with_db(|db| {
            Ok(Counts {
                photos: photos::count(db)?,
                cards: board::count_cards(db)?,
            })
        })
    }

    /// The stall control: how long the page must hold its thread for this frame (0 when it need not).
    pub fn stall_ms(&self) -> u64 {
        if self.port.control != Some(Control::Stall) {
            return 0;
        }
        let mut stall = self
            .stall
            .lock()
            .unwrap_or_else(|poisoned| poisoned.into_inner());
        if stall.stall_tick() {
            controls::STALL.as_millis() as u64
        } else {
            0
        }
    }

    /// The input-delay control: how long the page holds the reaction to an input (0 when the control is off).
    pub fn input_delay_ms(&self) -> u64 {
        if self.port.control == Some(Control::InputDelay) {
            controls::INPUT_DELAY.as_millis() as u64
        } else {
            0
        }
    }
}

#[cfg(test)]
#[path = "tests/state.rs"]
mod tests;
