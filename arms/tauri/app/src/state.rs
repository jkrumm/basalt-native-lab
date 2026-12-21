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

impl Lab {
    /// Opens the lab for `engine` under `home`, honouring `--lab-reset`. After a reset, `LAB_MANIFEST` (if set) seeds the
    /// empty database so the harness can start from a known catalogue.
    pub fn open(engine: Engine, port: Port, home: &Path) -> Result<Self, String> {
        let data = data_dir(home, engine);
        let thumbs = data.join("thumbs");
        let db_file = db_path(&data);
        fs::create_dir_all(&data).map_err(|e| format!("{}: {e}", data.display()))?;
        if port.reset {
            wipe(&db_file, &thumbs).map_err(|e| format!("--lab-reset: {e}"))?;
        }
        let mut db = Db::open(&db_file).map_err(|e| format!("{}: {e}", db_file.display()))?;
        if let Some(manifest) = std::env::var_os("LAB_MANIFEST") {
            lab_core::seed(&mut db, Path::new(&manifest))
                .map_err(|e| format!("LAB_MANIFEST: {e}"))?;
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
mod tests {
    use super::*;

    fn lab_in(dir: &Path, port: Port) -> Lab {
        Lab::open(Engine::Wry, port, dir).expect("open")
    }

    #[test]
    fn each_arm_has_its_own_data_dir() {
        let home = Path::new("/h");
        assert_eq!(data_dir(home, Engine::Cef), Path::new("/h/arms/tauri-cef"));
        assert_eq!(data_dir(home, Engine::Wry), Path::new("/h/arms/tauri-wry"));
    }

    #[test]
    fn an_opened_lab_is_empty_and_counts_zero() {
        let home = tempfile::tempdir().unwrap();
        let lab = lab_in(home.path(), Port::default());
        assert_eq!(
            lab.counts().unwrap(),
            Counts {
                photos: 0,
                cards: 0
            }
        );
    }

    #[test]
    fn reset_wipes_the_database_and_the_thumbnails() {
        let home = tempfile::tempdir().unwrap();
        let data = data_dir(home.path(), Engine::Wry);
        {
            let lab = lab_in(home.path(), Port::default());
            let thumb = data.join("thumbs").join("ab");
            fs::create_dir_all(&thumb).unwrap();
            fs::write(thumb.join("ab-64.jpg"), b"x").unwrap();
            lab.with_db(|db| db.meta("k").map(|_| ())).unwrap();
        }
        assert!(data.join("lab.db").exists());
        let _ = lab_in(
            home.path(),
            Port {
                reset: true,
                ..Port::default()
            },
        );
        assert!(!data.join("thumbs").join("ab").exists());
    }

    #[test]
    fn the_stall_control_asks_for_40_ms_on_every_60th_frame_and_only_when_asked() {
        let home = tempfile::tempdir().unwrap();
        let off = lab_in(home.path(), Port::default());
        assert!((0..120).all(|_| off.stall_ms() == 0));
        let on = lab_in(
            home.path(),
            Port {
                control: Some(Control::Stall),
                ..Port::default()
            },
        );
        let asked: Vec<usize> = (1..=180)
            .filter(|_| on.stall_ms() == 40)
            .map(|_| 1)
            .collect();
        assert_eq!(asked.len(), 3);
    }

    #[test]
    fn the_input_delay_control_is_50_ms_when_asked() {
        let home = tempfile::tempdir().unwrap();
        assert_eq!(lab_in(home.path(), Port::default()).input_delay_ms(), 0);
        let on = lab_in(
            home.path(),
            Port {
                control: Some(Control::InputDelay),
                ..Port::default()
            },
        );
        assert_eq!(on.input_delay_ms(), 50);
    }

    #[test]
    fn the_ballast_control_holds_200_mib() {
        let home = tempfile::tempdir().unwrap();
        let on = lab_in(
            home.path(),
            Port {
                control: Some(Control::Ballast),
                ..Port::default()
            },
        );
        assert_eq!(
            on._ballast.as_ref().map(Ballast::len),
            Some(controls::BALLAST_BYTES)
        );
    }
}
