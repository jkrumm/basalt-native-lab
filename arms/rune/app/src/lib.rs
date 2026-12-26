//! The Rune arm of the Basalt Lab (docs/SPEC.md): one crate for the Mac and the iPhone. The shell, the port, Photos,
//! the Board, the Reader and Theme are built.

mod actions;
mod board;
pub mod due;
mod due_view;
mod kit;
pub mod motion;
pub mod photos;
mod port;
pub mod reader;
mod shell;
// The screen tests under tests/ read the crate by its public name.
#[cfg(test)]
extern crate self as lab_rune;
#[cfg(test)]
mod tests;
pub mod theme;
mod thumbs;

use std::{cell::Cell, path::PathBuf, time::Duration};

use lab_core::{
    Db,
    controls::{self, Ballast, Stall, ThreadSleeper},
};
#[cfg(not(target_os = "macos"))]
use rune::App;
use rune::{AppSpec, Cx, El, PresentedOutcome, TextEdit, Tx};
use rune_kit_core::{
    KitEnv, KitTheme, SheetConfig, SheetDesktopPresentation, SheetDetent, SheetState,
};

use photos::Photos;
pub use port::Screen;
use port::{Args, Control, Counts, Paths, Runner, Stamps, sys};

/// The full arm, or its floor twin: the same shell and port, empty screens, no core.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Variant {
    Lab,
    Hello,
}

/// SH5's detents: half height and full under the safe area.
fn sheet_state() -> SheetState {
    SheetState::with_config(
        SheetConfig::default()
            .medium_fraction(0.5)
            .large_fraction(1.0)
            .top_margin(0.0)
            .desktop_presentation(SheetDesktopPresentation::Sheet),
    )
}

/// How long after a discarded frame `lab.ready` asks for another: slow enough to cost nothing behind another window.
const RETRY: Duration = Duration::from_millis(100);

/// A signpost that waits for the frame that shows its cause. The Mac posts when the display has shown it
/// (`Tx::after_presented`), so it is due at once; elsewhere it is due in the poll after the one that armed it.
#[derive(Debug, Clone, Copy, Default, PartialEq)]
enum Pending {
    #[default]
    No,
    Asked,
    Since(f64),
    /// The display discarded the frame (the window was not in front yet): due again on a later one.
    Lost,
}

impl Pending {
    /// True once, when the signpost is to be sent.
    fn due(&mut self, t: f64) -> bool {
        match *self {
            Pending::Asked | Pending::Lost if cfg!(target_os = "macos") => {
                *self = Pending::No;
                return true;
            }
            Pending::Asked => *self = Pending::Since(t),
            Pending::Since(at) if t > at => {
                *self = Pending::No;
                return true;
            }
            _ => {}
        }
        false
    }
}

pub struct State {
    pub screen: Screen,
    /// The iPhone layout; a scene picks it for headless trees.
    pub phone: bool,
    pub hello: bool,
    pub settings: theme::Settings,
    pub search: TextEdit,
    /// The toolbar's search field has the keyboard, so the card shortcuts are its own.
    search_focused: bool,
    pub sheet: SheetState,
    pub reader: reader::Reader,
    pub counts: Counts,
    pub board: board::BoardState,
    pub due: due_view::DueState,
    db: Option<Db>,
    /// The database, the manifest or the dataset did not open: no `lab.ready`.
    broken: bool,
    /// The window's width as the last view build saw it, for the iPhone's column pages.
    width: Cell<f32>,
    pub photos: Photos,
    kit_theme: KitTheme,
    control: Option<Control>,
    stall: Stall<ThreadSleeper>,
    frame: f64,
    _ballast: Option<Ballast>,
    /// The screen the last view build drew.
    built: Cell<Option<Screen>>,
    ready: Pending,
    presented: Pending,
    /// The viewer was drawn without its photo.
    awaiting_photo: bool,
    stamps: Option<Stamps>,
    footprint: Option<PathBuf>,
    home: PathBuf,
}

impl Default for State {
    fn default() -> Self {
        Self {
            screen: Screen::default(),
            phone: cfg!(target_os = "ios"),
            hello: false,
            settings: theme::Settings::default(),
            search: TextEdit::default(),
            search_focused: false,
            sheet: sheet_state(),
            reader: reader::Reader::default(),
            counts: Counts::default(),
            board: board::BoardState::default(),
            due: due_view::DueState::default(),
            db: None,
            broken: false,
            width: Cell::new(393.0),
            photos: Photos::default(),
            kit_theme: kit::theme(kit::ACCENTS[0], theme::Density::default()),
            control: None,
            stall: Stall::new(ThreadSleeper),
            frame: -1.0,
            _ballast: None,
            built: Cell::new(None),
            ready: Pending::Asked,
            presented: Pending::No,
            awaiting_photo: false,
            stamps: None,
            footprint: None,
            home: PathBuf::new(),
        }
    }
}

impl State {
    /// The input-delay control holds every reaction back; `lab.presented` follows with its frame.
    pub(crate) fn react(&mut self, tx: &mut Tx) {
        // Once per reaction, however many steps of it ask for the frame.
        if self.control == Some(Control::InputDelay) && self.presented != Pending::Asked {
            controls::input_delay(&ThreadSleeper);
        }
        self.presented = Pending::Asked;
        tx.request_poll();
    }

    pub(crate) fn navigate(&mut self, screen: Screen, tx: &mut Tx) {
        self.react(tx);
        if self.screen != screen {
            self.due.picker = None;
            self.screen = screen;
            self.ready = Pending::Asked;
        }
    }

    pub(crate) fn focus_search(&mut self, tx: &mut Tx) {
        self.react(tx);
        tx.focus("search", true);
    }

    pub(crate) fn open_sheet(&mut self, tx: &mut Tx) {
        self.react(tx);
        let _ = self.sheet.open_at(SheetDetent::Medium);
    }

    pub(crate) fn run_measurement(&mut self) {
        let Some(runner) = Runner::parse(include_str!("../../arm.toml")) else {
            return;
        };
        let stamp = std::time::SystemTime::now()
            .duration_since(std::time::UNIX_EPOCH)
            .unwrap_or_default();
        let (program, args) = runner.command(&self.home, &format!("owner-{}", stamp.as_secs()));
        if let Err(e) = std::process::Command::new(&program)
            .args(args)
            .env("LAB_ARM", "rune-mac")
            .spawn()
        {
            eprintln!("lab: runner {}: {e}", program.display());
        }
    }

    /// `lab.ready`'s frame was shown, or the display discarded it: then a later frame carries the signpost.
    fn answer_ready(&mut self, shown: bool) {
        if shown {
            self.post_ready();
        } else {
            self.ready = Pending::Lost;
        }
    }

    /// A discarded reaction is not stamped: no later frame is the one that showed it.
    fn answer_presented(&mut self, shown: bool) {
        if shown {
            self.post_presented();
        }
    }

    fn post_ready(&self) {
        sys::signpost_ready();
        self.mark("lab.ready");
        if let Some(file) = &self.footprint {
            write_footprint(file);
        }
    }

    fn post_presented(&self) {
        sys::signpost_presented();
        self.mark("lab.presented");
    }

    fn mark(&self, signpost: &str) {
        if let Some(stamps) = &self.stamps
            && let Err(e) = stamps.append(signpost, sys::now_ms())
        {
            eprintln!("lab: stamps: {e}");
        }
    }
}

pub fn view(s: &State, cx: &mut Cx<State>) -> El {
    let k = s.kit(KitEnv::of(cx));
    s.built.set(Some(s.screen));
    s.width.set(cx.window_size().0);
    if s.phone {
        shell::phone(s, &k, cx)
    } else {
        shell::mac(s, &k, cx)
    }
}

/// Every frame: the stall control, then the signposts whose frame has been presented.
fn poll(s: &mut State, t: f64, tx: &mut Tx) -> bool {
    // Counted on presented frames only, never woken for: a stall in a poll that draws nothing delays no frame.
    if s.control == Some(Control::Stall) && t > s.frame && s.stall.stall_tick() {
        sys::signpost_stall();
        s.mark("lab.stall");
    }
    s.frame = t;
    // Photos is ready once its thumbnails are on screen.
    let shown = if s.screen != Screen::Photos || s.hello {
        Some(true)
    } else {
        s.photos.ready()
    };
    // Nothing to wait for: no frame of this screen will ever be ready.
    if s.broken || shown == Some(false) {
        s.ready = Pending::No;
    }
    if s.built.get() == Some(s.screen) && shown == Some(true) && s.ready.due(t) {
        post(s, tx, State::answer_ready);
    }
    if s.presented.due(t) {
        post(s, tx, State::answer_presented);
    }
    let awaiting = s.screen == Screen::Photos && s.photos.awaits_photo();
    let landed = s.awaiting_photo && !awaiting;
    s.awaiting_photo = awaiting;
    s.poll_due(tx);
    #[cfg(target_os = "macos")]
    mac::sync_menu(s);
    if awaiting || !matches!(s.ready, Pending::No | Pending::Lost) || s.presented != Pending::No {
        tx.wake_after(Duration::from_millis(4));
    } else if s.ready == Pending::Lost {
        tx.wake_after(RETRY);
    }
    landed
}

/// Answers a signpost for the frame that is being drawn: on the Mac once the display has shown or discarded it; on the
/// iPhone at once.
fn post(s: &mut State, tx: &mut Tx, answer: fn(&mut State, bool)) {
    if cfg!(target_os = "macos") {
        tx.after_presented(move |s: &mut State, outcome, tx| {
            answer(s, matches!(outcome, PresentedOutcome::Presented(_)));
            if s.ready == Pending::Lost {
                tx.wake_after(RETRY);
            }
        });
    } else {
        answer(s, true);
    }
}

fn write_footprint(file: &std::path::Path) {
    if let Some(mib) = sys::footprint_mib()
        && let Err(e) = port::append_footprint(file, sys::now_ms(), mib)
    {
        eprintln!("lab: footprint: {e}");
    }
}

/// A headless scene of the Photos screen: the catalogue of the dataset on this host, else placeholders.
fn scene(s: &mut State, phone: bool) {
    s.phone = phone;
    s.screen = Screen::Photos;
    let p = paths(
        &port::lab_home(),
        if phone { "rune-ios" } else { "rune-mac" },
    );
    s.photos = Photos::from_manifest(&p.manifest, &p.images)
        .unwrap_or_else(|| Photos::placeholders(10_000));
}

/// A headless scene of the Theme screen.
fn themed(s: &mut State, phone: bool, settings: theme::Settings) {
    s.phone = phone;
    s.screen = Screen::Theme;
    s.settings = settings;
}

fn scheme_scene(s: &mut State, scheme: theme::Scheme, contrast: theme::Contrast) {
    let settings = theme::Settings {
        scheme,
        contrast,
        ..theme::Settings::default()
    };
    themed(s, false, settings);
}

fn spec() -> AppSpec<State> {
    AppSpec {
        scenes: &[
            ("shell", |s| s.phone = false),
            ("shell-phone", |s| s.phone = true),
            ("board", |s| {
                s.phone = false;
                board::demo(s);
            }),
            ("board-phone", |s| {
                s.phone = true;
                board::demo(s);
            }),
            ("due", |s| {
                s.phone = false;
                board::demo(s);
                s.screen = Screen::Due;
            }),
            ("due-phone", |s| {
                s.phone = true;
                board::demo(s);
                s.screen = Screen::Due;
            }),
            ("photos", |s| scene(s, false)),
            ("photos-phone", |s| scene(s, true)),
            ("viewer", |s| {
                scene(s, false);
                s.photos.open(0);
            }),
            ("reader", |s| {
                s.phone = false;
                s.screen = Screen::Reader;
            }),
            ("reader-phone", |s| {
                s.phone = true;
                s.screen = Screen::Reader;
            }),
            ("theme", |s| themed(s, false, theme::Settings::default())),
            ("theme-phone", |s| {
                themed(s, true, theme::Settings::default())
            }),
            ("theme-light", |s| {
                scheme_scene(s, theme::Scheme::Light, theme::Contrast::Off)
            }),
            ("theme-dark", |s| {
                scheme_scene(s, theme::Scheme::Dark, theme::Contrast::Off)
            }),
            ("theme-light-contrast", |s| {
                scheme_scene(s, theme::Scheme::Light, theme::Contrast::On)
            }),
            ("theme-dark-contrast", |s| {
                scheme_scene(s, theme::Scheme::Dark, theme::Contrast::On)
            }),
            ("reader-chart", |s| {
                s.phone = false;
                s.screen = Screen::Reader;
                s.reader.hover = Some(180);
            }),
        ],
        poll: Some(poll),
        on_key: Some(photos::key),
        ..AppSpec::new("Basalt Lab (Rune)", (1280.0, 800.0), State::default, view)
    }
}

/// The flags of Rune's headless tooling: such a run opens no data, tray or menu.
fn headless() -> bool {
    std::env::args().any(|a| {
        matches!(
            a.as_str(),
            "--snap"
                | "--tree"
                | "--script"
                | "--list-scenes"
                | "--list-windows"
                | "--trace"
                | "--strip"
                | "--video"
                | "--html"
        )
    })
}

/// The state of a real launch: the port's arguments applied, the arm's data opened.
fn launch(variant: Variant, args: Args) -> State {
    let arm = if cfg!(target_os = "ios") {
        "rune-ios"
    } else {
        "rune-mac"
    };
    let home = port::lab_home();
    let mut s = State {
        hello: variant == Variant::Hello,
        screen: args.goto.unwrap_or_default(),
        control: args.control,
        _ballast: (args.control == Some(Control::Ballast)).then(Ballast::new),
        home: home.clone(),
        ..State::default()
    };
    if headless() {
        return s;
    }
    #[cfg(target_os = "ios")]
    {
        let documents =
            PathBuf::from(std::env::var_os("HOME").unwrap_or_default()).join("Documents");
        match Stamps::start(documents.join("lab/results.jsonl"), sys::process_start_ms()) {
            Ok(stamps) => s.stamps = Some(stamps),
            Err(e) => eprintln!("lab: stamps: {e}"),
        }
        let file = documents.join("lab-footprint.jsonl");
        if let Err(e) = std::fs::write(&file, "") {
            eprintln!("lab: footprint: {e}");
        }
        // One line a second, off the main thread (harness/ios-runner/AGENTS.md); each lab.ready adds one more.
        let tick = file.clone();
        std::thread::spawn(move || {
            loop {
                write_footprint(&tick);
                std::thread::sleep(Duration::from_secs(1));
            }
        });
        s.footprint = Some(file);
    }
    s.due.notifier = Some(Box::new(port::SystemNotifier));
    if variant == Variant::Lab {
        let paths = paths(&home, arm);
        s.broken = !paths.manifest.is_file() || !paths.images.is_dir();
        match port::open_lab(&paths, args.reset) {
            Ok((db, counts)) => {
                match lab_core::photos::page(&db, 0, counts.photos) {
                    Ok(items) => s.photos = Photos::new(items, &paths.images, false),
                    Err(e) => {
                        eprintln!("lab: photos: {e}");
                        s.broken = true;
                    }
                }
                s.db = Some(db);
                s.counts = counts;
                s.load_board();
            }
            Err(e) => {
                eprintln!("lab: {e}");
                s.broken = true;
            }
        }
    }
    s
}

fn paths(home: &std::path::Path, arm: &str) -> Paths {
    #[cfg(target_os = "ios")]
    let group = sys::group_container();
    #[cfg(not(target_os = "ios"))]
    let group: Option<PathBuf> = None;
    let images = std::env::var_os("LAB_DATASET_DIR").map(PathBuf::from);
    port::paths(home, arm, images, group.as_deref())
}

pub fn start(variant: Variant) {
    let args = Args::parse(std::env::args().skip(1)).unwrap_or_else(|e| {
        eprintln!("lab: {e}");
        std::process::exit(2);
    });
    let state = launch(variant, args);
    #[cfg(target_os = "macos")]
    mac::run(state);
    #[cfg(not(target_os = "macos"))]
    {
        let app = App::new(spec()).with_state(state);
        open_due_on_click(app.handle());
        app.run();
    }
}

/// A chosen notification opens "Due". Set before the app runs, so the click that launched it arrives too.
fn open_due_on_click(handle: rune::AppHandle<State>) {
    rune_notify::on_click(move |click| {
        if click.id.starts_with(due::ID_PREFIX) {
            handle.update(|s, tx| s.navigate(Screen::Due, tx));
            handle.open();
        }
    });
}

#[cfg(target_os = "macos")]
mod mac;
