//! The port (PROTOCOL.md section 4): the launch arguments, the arm's data, the signposts, the iPhone result files and the
//! owner-lane runner. Nothing here draws.

use std::{
    fs,
    io::{self, Write as _},
    path::{Path, PathBuf},
};

use lab_core::{Db, board, photos};

/// A screen of the app.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Default)]
pub enum Screen {
    #[default]
    Photos,
    Board,
    Reader,
    Theme,
    Due,
}

impl Screen {
    pub const ALL: [Screen; 5] = [
        Screen::Photos,
        Screen::Board,
        Screen::Reader,
        Screen::Theme,
        Screen::Due,
    ];

    pub fn name(self) -> &'static str {
        match self {
            Screen::Photos => "photos",
            Screen::Board => "board",
            Screen::Reader => "reader",
            Screen::Theme => "theme",
            Screen::Due => "due",
        }
    }

    pub fn title(self) -> &'static str {
        match self {
            Screen::Photos => "Photos",
            Screen::Board => "Board",
            Screen::Reader => "Reader",
            Screen::Theme => "Theme",
            Screen::Due => "Due",
        }
    }

    /// The key of its sidebar or tab bar item.
    pub fn nav_key(self) -> &'static str {
        match self {
            Screen::Photos => "nav-photos",
            Screen::Board => "nav-board",
            Screen::Reader => "nav-reader",
            Screen::Theme => "nav-theme",
            Screen::Due => "nav-due",
        }
    }
}

/// A positive control (PROTOCOL.md section 3).
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Control {
    Stall,
    Ballast,
    InputDelay,
}

/// What the harness asked for at launch.
#[derive(Debug, Clone, Copy, Default, PartialEq, Eq)]
pub struct Args {
    pub reset: bool,
    pub goto: Option<Screen>,
    pub control: Option<Control>,
}

impl Args {
    /// Reads the arguments after the program name: `--flag value` and `--flag=value`. Anything else (the system's
    /// `-psn_..`, Rune's own tooling flags) is ignored.
    pub fn parse<I, S>(args: I) -> Result<Self, String>
    where
        I: IntoIterator<Item = S>,
        S: AsRef<str>,
    {
        let mut out = Self::default();
        let mut args = args.into_iter();
        while let Some(arg) = args.next() {
            let (flag, inline) = match arg.as_ref().split_once('=') {
                Some((flag, value)) => (flag.to_owned(), Some(value.to_owned())),
                None => (arg.as_ref().to_owned(), None),
            };
            let mut value = || {
                inline
                    .clone()
                    .or_else(|| args.next().map(|v| v.as_ref().to_owned()))
                    .ok_or_else(|| format!("{flag} needs a value"))
            };
            match flag.as_str() {
                "--lab-reset" => out.reset = true,
                "--lab-goto" => {
                    let name = value()?;
                    let screen = Screen::ALL.into_iter().find(|s| s.name() == name);
                    let screen =
                        screen.ok_or_else(|| format!("--lab-goto: unknown screen {name:?}"))?;
                    if out.goto.replace(screen).is_some() {
                        return Err("--lab-goto given twice".to_owned());
                    }
                }
                "--lab-control" => {
                    let control = match value()?.as_str() {
                        "stall" => Control::Stall,
                        "ballast" => Control::Ballast,
                        "input-delay" => Control::InputDelay,
                        other => return Err(format!("--lab-control: unknown control {other:?}")),
                    };
                    if out.control.replace(control).is_some() {
                        return Err("--lab-control given twice".to_owned());
                    }
                }
                _ => {}
            }
        }
        Ok(out)
    }
}

/// Where the arm's data and the dataset live.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Paths {
    /// The arm's own database and thumbnails.
    pub data: PathBuf,
    /// The photo files.
    pub images: PathBuf,
    /// The dataset manifest beside them.
    pub manifest: PathBuf,
}

/// The lab's home: `BASALT_LAB_HOME`, else `~/BasaltLab` (the app's Application Support on the iPhone, whose home is
/// not writable).
pub fn lab_home() -> PathBuf {
    if let Some(home) = std::env::var_os("BASALT_LAB_HOME") {
        return PathBuf::from(home);
    }
    let home = PathBuf::from(std::env::var_os("HOME").unwrap_or_default());
    if cfg!(target_os = "ios") {
        home.join("Library/Application Support/BasaltLab")
    } else {
        home.join("BasaltLab")
    }
}

/// The arm's paths. `group` is the App Group container the iPhone shares the photos through
/// (`<container>/Library/dataset`, what `make dataset-phone` fills).
pub fn paths(home: &Path, arm: &str, images_env: Option<PathBuf>, group: Option<&Path>) -> Paths {
    let data = home.join("arms").join(arm);
    let dataset = group
        .map(|g| g.join("Library/dataset"))
        .unwrap_or_else(|| home.join("dataset"));
    let images = images_env.unwrap_or_else(|| dataset.join("images"));
    let manifest = images.parent().unwrap_or(&dataset).join("manifest.json");
    Paths {
        data,
        images,
        manifest,
    }
}

/// The photo and card counts.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Default)]
pub struct Counts {
    pub photos: u64,
    pub cards: u64,
}

/// `--lab-reset`: removes the database, its WAL files and the thumbnail cache.
pub fn wipe(data: &Path) -> io::Result<()> {
    let db = data.join("lab.db");
    for suffix in ["", "-wal", "-shm"] {
        let mut name = db.as_os_str().to_owned();
        name.push(suffix);
        match fs::remove_file(PathBuf::from(name)) {
            Err(e) if e.kind() != io::ErrorKind::NotFound => return Err(e),
            _ => {}
        }
    }
    match fs::remove_dir_all(data.join("thumbs")) {
        Err(e) if e.kind() != io::ErrorKind::NotFound => Err(e),
        _ => Ok(()),
    }
}

/// Opens the arm's database (wiping it first on `--lab-reset`), seeds an empty one from the manifest beside the images,
/// and counts it. Without the manifest the catalogue stays empty.
pub fn open_lab(paths: &Paths, reset: bool) -> Result<(Db, Counts), String> {
    fs::create_dir_all(&paths.data).map_err(|e| format!("{}: {e}", paths.data.display()))?;
    if reset {
        wipe(&paths.data).map_err(|e| format!("--lab-reset: {e}"))?;
    }
    let file = paths.data.join("lab.db");
    let mut db = Db::open(&file).map_err(|e| format!("{}: {e}", file.display()))?;
    if paths.manifest.is_file() {
        lab_core::seed(&mut db, &paths.manifest)
            .map_err(|e| format!("{}: {e}", paths.manifest.display()))?;
    } else {
        eprintln!(
            "lab: no {}, the catalogue stays empty",
            paths.manifest.display()
        );
    }
    let counts = Counts {
        photos: photos::count(&db).map_err(|e| e.to_string())?,
        cards: board::count_cards(&db).map_err(|e| e.to_string())?,
    };
    Ok((db, counts))
}

/// The iPhone's `Documents/lab/results.jsonl`: started over at every launch with the `exec` line, one
/// `{"signpost":<name>,"t":<ms of mach_continuous_time>}` line each (harness/ios-runner/AGENTS.md).
#[derive(Debug, Clone)]
pub struct Stamps {
    file: PathBuf,
}

impl Stamps {
    #[cfg_attr(not(target_os = "ios"), allow(dead_code))]
    pub fn start(file: PathBuf, exec_ms: Option<f64>) -> io::Result<Self> {
        if let Some(parent) = file.parent() {
            fs::create_dir_all(parent)?;
        }
        fs::write(&file, "")?;
        let stamps = Self { file };
        if let Some(t) = exec_ms {
            stamps.append("exec", t)?;
        }
        Ok(stamps)
    }

    pub fn append(&self, signpost: &str, t: f64) -> io::Result<()> {
        append_line(
            &self.file,
            &format!("{{\"signpost\":\"{signpost}\",\"t\":{t:.1}}}"),
        )
    }
}

/// One `{"t","mib"}` line of `Documents/lab-footprint.jsonl`.
pub fn append_footprint(file: &Path, t: f64, mib: f64) -> io::Result<()> {
    append_line(file, &format!("{{\"t\":{t:.1},\"mib\":{mib:.1}}}"))
}

fn append_line(file: &Path, line: &str) -> io::Result<()> {
    let mut f = fs::OpenOptions::new()
        .append(true)
        .create(true)
        .open(file)?;
    f.write_all(format!("{line}\n").as_bytes())
}

/// The owner-lane runner of Lab > Run Measurement: `runner` and `runner_args` at the top of arm.toml.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Runner {
    pub program: String,
    pub args: Vec<String>,
}

impl Runner {
    pub fn parse(arm_file: &str) -> Option<Self> {
        let value = |key: &str| {
            arm_file
                .lines()
                .take_while(|l| !l.starts_with('['))
                .filter_map(|l| l.split_once('='))
                .find(|(k, _)| k.trim() == key)
                .map(|(_, v)| {
                    v.split('"')
                        .skip(1)
                        .step_by(2)
                        .map(str::to_owned)
                        .collect::<Vec<_>>()
                })
        };
        let program = value("runner")?.into_iter().next()?;
        Some(Self {
            program,
            args: value("runner_args").unwrap_or_default(),
        })
    }

    /// `LAB_RUNNER` replaces the program; a bare name is looked up in `<home>/bin`; `{campaign}` and `{root}`
    /// (`LAB_REPO`, else `<home>/repo`) are filled in.
    pub fn command(&self, home: &Path, campaign: &str) -> (PathBuf, Vec<String>) {
        let name = std::env::var("LAB_RUNNER")
            .ok()
            .filter(|v| !v.is_empty())
            .unwrap_or_else(|| self.program.clone());
        let program = if name.contains('/') {
            PathBuf::from(name)
        } else {
            home.join("bin").join(name)
        };
        let root =
            std::env::var("LAB_REPO").unwrap_or_else(|_| home.join("repo").display().to_string());
        let args = self
            .args
            .iter()
            .map(|a| a.replace("{campaign}", campaign).replace("{root}", &root))
            .collect();
        (program, args)
    }
}

/// The system's pending notifications through `due.m`.
pub struct SystemNotifier;

impl crate::due::Notifier for SystemNotifier {
    fn sync(&mut self, pending: &[crate::due::Reminder], ask: bool) {
        let list: String = pending
            .iter()
            .map(|r| {
                let title = r.title.replace(['\t', '\n', '\0'], " ");
                let day = r.day;
                format!(
                    "{}\t{}\t{}\t{}\t{title}\n",
                    r.card, day.year, day.month, day.day
                )
            })
            .collect();
        sys::due_sync(&list, ask);
    }
}

/// The calls into `lab.c` and `due.m`; no-ops off Apple platforms.
pub mod sys {
    #![allow(unsafe_code)]

    use crate::due::{Day, Now};

    #[cfg(target_vendor = "apple")]
    mod ffi {
        unsafe extern "C" {
            pub safe fn lab_signpost_ready();
            pub safe fn lab_signpost_presented();
            pub safe fn lab_signpost_stall();
            pub safe fn lab_now_ms() -> f64;
            #[cfg_attr(not(target_os = "ios"), allow(dead_code))]
            pub safe fn lab_process_start_ms() -> f64;
            pub safe fn lab_footprint_mib() -> f64;
            pub safe fn lab_local_now() -> i64;
            pub unsafe fn lab_picker_attach(
                host: *mut std::ffi::c_void,
                year: i32,
                month: i32,
                day: i32,
            );
            pub unsafe fn lab_picker_value(host: *mut std::ffi::c_void) -> i32;
            pub unsafe fn lab_due_sync(list: *const std::ffi::c_char, ask: i32);
        }
    }

    /// The local date and hour.
    pub fn local_now() -> Now {
        #[cfg(target_vendor = "apple")]
        let packed = ffi::lab_local_now();
        #[cfg(not(target_vendor = "apple"))]
        let packed: i64 = 1970_01_01_00;
        Now {
            day: Day {
                year: (packed / 1_000_000) as i32,
                month: (packed / 10_000 % 100) as u32,
                day: (packed / 100 % 100) as u32,
            },
            hour: (packed % 100) as u32,
        }
    }

    pub fn due_sync(list: &str, ask: bool) {
        #[cfg(target_vendor = "apple")]
        if let Ok(list) = std::ffi::CString::new(list) {
            // SAFETY: a NUL-terminated string that due.m copies before it returns.
            unsafe { ffi::lab_due_sync(list.as_ptr(), i32::from(ask)) };
        }
        #[cfg(not(target_vendor = "apple"))]
        let _ = (list, ask);
    }

    /// The `NSView` or `UIView` of a hosted view, once it is in a window. Main thread only.
    #[cfg(target_vendor = "apple")]
    fn host(view: &rune::NativeView) -> Option<*mut std::ffi::c_void> {
        use rune::raw_window_handle::{HasWindowHandle, RawWindowHandle};
        if !view.in_window() {
            return None;
        }
        match view.window_handle().ok()?.as_raw() {
            #[cfg(target_os = "macos")]
            RawWindowHandle::AppKit(h) => Some(h.ns_view.as_ptr()),
            #[cfg(target_os = "ios")]
            RawWindowHandle::UiKit(h) => Some(h.ui_view.as_ptr()),
            _ => None,
        }
    }

    /// Puts the platform's date control into `view`; false while the view is in no window yet.
    pub fn attach_picker(view: &rune::NativeView, day: Day) -> bool {
        #[cfg(target_vendor = "apple")]
        if let Some(host) = host(view) {
            // SAFETY: `host` is the live view of the slot, used on the main thread that owns it.
            unsafe {
                ffi::lab_picker_attach(host, day.year, day.month as i32, day.day as i32);
            }
            return true;
        }
        let _ = (view, day);
        false
    }

    /// The day the control in `view` shows.
    pub fn picked(view: &rune::NativeView) -> Option<Day> {
        #[cfg(target_vendor = "apple")]
        if let Some(host) = host(view) {
            // SAFETY: as in `attach_picker`.
            let packed = unsafe { ffi::lab_picker_value(host) };
            return (packed > 0).then_some(Day {
                year: packed / 10_000,
                month: (packed / 100 % 100) as u32,
                day: (packed % 100) as u32,
            });
        }
        let _ = view;
        None
    }

    pub fn signpost_ready() {
        #[cfg(target_vendor = "apple")]
        ffi::lab_signpost_ready();
    }

    pub fn signpost_presented() {
        #[cfg(target_vendor = "apple")]
        ffi::lab_signpost_presented();
    }

    pub fn signpost_stall() {
        #[cfg(target_vendor = "apple")]
        ffi::lab_signpost_stall();
    }

    /// Milliseconds of `mach_continuous_time`, the clock of every stamp; 0 off Apple platforms.
    pub fn now_ms() -> f64 {
        #[cfg(target_vendor = "apple")]
        return ffi::lab_now_ms();
        #[cfg(not(target_vendor = "apple"))]
        0.0
    }

    #[cfg_attr(not(target_os = "ios"), allow(dead_code))]
    pub fn process_start_ms() -> Option<f64> {
        #[cfg(target_vendor = "apple")]
        return Some(ffi::lab_process_start_ms()).filter(|t| *t >= 0.0);
        #[cfg(not(target_vendor = "apple"))]
        None
    }

    pub fn footprint_mib() -> Option<f64> {
        #[cfg(target_vendor = "apple")]
        return Some(ffi::lab_footprint_mib()).filter(|m| *m >= 0.0);
        #[cfg(not(target_vendor = "apple"))]
        None
    }

    /// The container of the App Group the iPhone arms share the photos through; nil without the entitlement.
    #[cfg(target_os = "ios")]
    pub fn group_container() -> Option<std::path::PathBuf> {
        use objc2_foundation::{NSFileManager, NSString};
        let group = NSString::from_str("group.com.jkrumm.basaltlab");
        let url = NSFileManager::defaultManager()
            .containerURLForSecurityApplicationGroupIdentifier(&group)?;
        Some(std::path::PathBuf::from(url.path()?.to_string()))
    }
}
