//! The lab behind the TSX app, an nshm that TSX imports as `lab-nsh`. `Lab` is the port of PROTOCOL.md section 4. With the
//! feature `core` the module also links `lab-core`, `imageio` and `theme` directly: `Photos`, `Board`, `Reader` and `Theme`,
//! whose functions carry the names of `core/ffi`'s surface in camel case. The hello twin builds it without `core`.
//!
//! `Lab.launch` opens the lab for all of them, once, before the first render and so on the calling thread. Every other call
//! that touches a file is `async`, runs on a worker and rejects with the core's message.

use std::{
    ffi::CString,
    path::Path,
    sync::{Mutex, MutexGuard, PoisonError},
    time::Duration,
};

use nsh_core::prelude::*;

#[cfg(feature = "core")]
mod board;
#[cfg(feature = "core")]
mod library;
#[cfg(feature = "core")]
mod photos;
mod platform;
mod port;
#[cfg(feature = "core")]
mod reader;
#[cfg(feature = "core")]
mod theme;

#[cfg(feature = "core")]
pub use {
    board::{Board, Card, Column},
    photos::{Photo, Photos},
    reader::{Chapter, ChapterInfo, Reader, SeriesPoint},
    theme::{AccentPreset, Theme, ThemeSet},
};

use port::{Args, Control, Counts, Runner, Stamps};

#[native_module("lab-nsh")]
fn native(registry: &mut Registry) {
    registry.module::<Lab>();
    #[cfg(feature = "core")]
    {
        registry.module::<Photos>();
        registry.module::<Board>();
        registry.module::<Reader>();
        registry.module::<Theme>();
    }
}

/// What the launch decided, for the first render.
#[derive(Debug, Clone, PartialEq, JsObject)]
pub struct Launch {
    /// The screen of `--lab-goto`, else photos.
    pub screen: String,
    /// `--lab-reset` was given: the caller clears nsh's Storage too.
    pub reset: bool,
    /// Photos in the catalogue.
    pub photos: u32,
    /// Cards on the board.
    pub cards: u32,
    /// Why the lab did not open; nothing posts `lab.ready` then.
    pub failure: Option<String>,
}

/// The input-delay control's hold, as lab-core's (PROTOCOL.md section 3).
const INPUT_DELAY: Duration = Duration::from_millis(50);

/// The state of this launch that the signposts and the controls need.
#[derive(Default)]
struct Session {
    stamps: Option<Stamps>,
    input_delay: bool,
    #[cfg(feature = "core")]
    stall: bool,
    #[expect(dead_code, reason = "held for its memory, never read")]
    ballast: Option<Vec<u8>>,
}

static SESSION: Mutex<Option<Session>> = Mutex::new(None);

fn session() -> MutexGuard<'static, Option<Session>> {
    SESSION.lock().unwrap_or_else(PoisonError::into_inner)
}

/// The port of the lab: launch, signposts, controls and the measurement runner.
#[module]
pub struct Lab;

#[module]
impl Lab {
    /// Reads the launch arguments, starts the iPhone's result files and opens the lab. Call it once, before the first render.
    pub fn launch() -> Launch {
        // Headless tests have no data directory: they get a home of their own, never the user's.
        let headless = nsh_core::data_dir().is_none();
        launch(headless, nsh_core::cache_dir().as_deref())
    }

    /// Under `--lab-control stall`, starts the stalls on the UI thread. Call it once, after `launch`.
    //
    // nsh runs TSX and Rust modules beside the UI thread, where a sleep delays no frame.
    pub fn start_stall(cx: &mut ModuleCx) {
        #[cfg(feature = "core")]
        if session().as_ref().is_some_and(|s| s.stall) {
            drop(cx.run_on_main_thread(|| {
                use lab_core::controls::{Stall, ThreadSleeper};
                let mut stall = Stall::new(ThreadSleeper);
                platform::every_frame(move || {
                    if stall.stall_tick() {
                        platform::signpost_stall();
                        stamp("lab.stall");
                    }
                });
            }));
        }
        #[cfg(not(feature = "core"))]
        let _ = cx;
    }

    /// Posts `lab.ready` for `screen` once the frame that shows what this turn mounted is on screen.
    pub fn ready(screen: String, cx: &mut ModuleCx) {
        let Ok(name) = CString::new(screen) else {
            return;
        };
        drop(cx.run_on_main_thread(move || {
            platform::after_next_frame(move || {
                platform::signpost_ready(&name);
                stamp("lab.ready");
            });
        }));
    }

    /// Posts `lab.presented` once the frame that shows what this turn changed is on screen.
    pub fn presented(cx: &mut ModuleCx) {
        drop(cx.run_on_main_thread(|| {
            platform::after_next_frame(|| {
                platform::signpost_presented();
                stamp("lab.presented");
            });
        }));
    }

    /// Under `--lab-control input-delay`, holds the reaction to an input back. Call it before the reaction.
    pub fn before_reaction() {
        let delays = session().as_ref().is_some_and(|s| s.input_delay);
        #[cfg(feature = "core")]
        if delays {
            lab_core::controls::input_delay(&lab_core::controls::ThreadSleeper);
        }
        #[cfg(not(feature = "core"))]
        let _ = delays;
    }

    /// Under `--lab-control input-delay` on the Mac, holds each typed key back before the field draws it. Call it once, after
    /// `launch`.
    pub fn hold_typed_keys(cx: &mut ModuleCx) {
        if session().as_ref().is_some_and(|s| s.input_delay) {
            drop(cx.run_on_main_thread(|| platform::hold_typed_keys(INPUT_DELAY)));
        }
    }

    /// Whether the system asks for increased contrast; nsh itself does not report it.
    pub async fn increased_contrast() -> Result<bool, String> {
        run_on_main_thread(platform::increased_contrast)
            .await
            .map_err(|e| e.to_string())
    }

    /// Lab > Run Measurement: starts the owner lane's runner of arm.toml.
    pub fn run_measurement() -> Result<(), String> {
        let runner = Runner::parse(include_str!("../../../arm.toml"))
            .ok_or_else(|| "arm.toml names no runner".to_owned())?;
        let stamp = std::time::SystemTime::now()
            .duration_since(std::time::UNIX_EPOCH)
            .map_err(|e| e.to_string())?;
        let campaign = format!("owner-{}", stamp.as_secs());
        let (program, args) = runner.command(&port::lab_home(), &campaign);
        std::process::Command::new(&program)
            .args(args)
            .env("LAB_ARM", "nsh-mac")
            .spawn()
            .map(drop)
            .map_err(|e| format!("{}: {e}", program.display()))
    }
}

fn launch(headless: bool, cache: Option<&Path>) -> Launch {
    let (args, bad_args) = match Args::parse(std::env::args().skip(1)) {
        Ok(args) => (args, None),
        Err(e) => (Args::default(), Some(e)),
    };
    let mut session = Session {
        input_delay: args.control == Some(Control::InputDelay),
        #[cfg(feature = "core")]
        stall: args.control == Some(Control::Stall),
        ballast: ballast_for(args.control),
        ..Session::default()
    };
    if cfg!(target_os = "ios") && !headless {
        session.stamps = start_result_files();
    } else if !headless && let Some(file) = std::env::var_os("LAB_SIGNPOSTS") {
        // On the Mac labdrive reads the stamps: the live signpost stream needs an administrator.
        session.stamps = Stamps::start(file.into(), None)
            .inspect_err(|e| eprintln!("lab: results: {e}"))
            .ok();
    }
    let opened = match bad_args {
        Some(e) => Err(e),
        None => open(headless, args.reset, cache),
    };
    *self::session() = Some(session);

    let (counts, failure) = match opened {
        Ok(counts) => (counts, None),
        Err(e) => {
            eprintln!("lab: {e}");
            (Counts::default(), Some(e))
        }
    };
    Launch {
        screen: args.goto.unwrap_or_default().name().to_owned(),
        reset: args.reset,
        photos: counts.photos,
        cards: counts.cards,
        failure,
    }
}

/// Opens the arm's data. The twin has none, so it only resets.
fn open(headless: bool, reset: bool, cache: Option<&Path>) -> Result<Counts, String> {
    let home = if headless {
        std::env::temp_dir().join(format!("lab-nsh-headless-{}", std::process::id()))
    } else {
        port::lab_home()
    };
    let arm = if cfg!(feature = "core") {
        "nsh"
    } else {
        "nsh-hello"
    };
    let images = std::env::var_os("LAB_DATASET_DIR").map(Into::into);
    let paths = port::paths(&home, arm, images, platform::group_container().as_deref());
    if reset {
        port::wipe(&paths.data, cache).map_err(|e| format!("--lab-reset: {e}"))?;
    }
    #[cfg(feature = "core")]
    return library::open(&paths);
    #[cfg(not(feature = "core"))]
    Ok(Counts::default())
}

/// The iPhone's two files in Documents: `lab/results.jsonl`, and one footprint line a second from a thread of its own.
fn start_result_files() -> Option<Stamps> {
    let documents = Path::new(&std::env::var_os("HOME")?).join("Documents");
    let footprint = documents.join("lab-footprint.jsonl");
    if let Err(e) = std::fs::write(&footprint, "") {
        eprintln!("lab: {}: {e}", footprint.display());
    } else {
        std::thread::spawn(move || {
            loop {
                if let Some(mib) = platform::footprint_mib()
                    && let Err(e) = port::append_footprint(&footprint, platform::now_ms(), mib)
                {
                    eprintln!("lab: footprint: {e}");
                }
                std::thread::sleep(Duration::from_secs(1));
            }
        });
    }
    Stamps::start(
        documents.join("lab/results.jsonl"),
        platform::process_start_ms(),
    )
    .inspect_err(|e| eprintln!("lab: results: {e}"))
    .ok()
}

/// The ballast control's bytes: lab-core's 200 MiB (PROTOCOL.md section 3, 200 MB +/- 10 %). Held here and not through
/// lab-core, so the hello twin, which links no core, holds it as the app does.
const BALLAST_BYTES: usize = 200 * 1024 * 1024;

/// The memory the ballast control holds: every byte written, so every page is resident.
fn ballast_for(control: Option<Control>) -> Option<Vec<u8>> {
    (control == Some(Control::Ballast)).then(|| std::hint::black_box(vec![0xA5; BALLAST_BYTES]))
}

fn stamp(signpost: &str) {
    let t = platform::now_ms();
    if let Some(stamps) = session().as_ref().and_then(|s| s.stamps.as_ref())
        && let Err(e) = stamps.append(signpost, t)
    {
        eprintln!("lab: results: {e}");
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn the_ballast_control_holds_200_mib_without_the_core() {
        assert_eq!(
            ballast_for(Some(Control::Ballast)).map(|b| b.len()),
            Some(209_715_200)
        );
        assert!(ballast_for(Some(Control::Stall)).is_none());
        assert!(ballast_for(None).is_none());
    }
}
