//! The Rune arm of the Basalt Lab (docs/SPEC.md): one crate for the Mac and the iPhone. The shell, the port, Photos,
//! the Board and the Reader are built; Theme is a placeholder until its row.

mod actions;
mod board;
mod kit;
pub mod photos;
mod port;
pub mod reader;
mod shell;
#[cfg(test)]
mod tests;
mod thumbs;

use std::{cell::Cell, path::PathBuf, time::Duration};

use lab_core::{
    Db,
    controls::{self, Ballast, Stall, ThreadSleeper},
};
#[cfg(not(target_os = "macos"))]
use rune::App;
use rune::{AppSpec, ColorScheme, Cx, El, TextEdit, Tx};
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

/// The scheme the toggle cycles (T1).
#[derive(Debug, Clone, Copy, PartialEq, Eq, Default)]
pub enum Scheme {
    #[default]
    System,
    Light,
    Dark,
}

impl Scheme {
    fn next(self) -> Self {
        match self {
            Scheme::System => Scheme::Light,
            Scheme::Light => Scheme::Dark,
            Scheme::Dark => Scheme::System,
        }
    }

    pub fn title(self) -> &'static str {
        match self {
            Scheme::System => "Auto",
            Scheme::Light => "Light",
            Scheme::Dark => "Dark",
        }
    }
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

/// A signpost that waits for the frame that shows its cause: the poll after the one that armed it.
#[derive(Debug, Clone, Copy, Default, PartialEq)]
enum Pending {
    #[default]
    No,
    Asked,
    Since(f64),
}

impl Pending {
    /// True once, on the first call of a later frame than the one it was asked in.
    fn due(&mut self, t: f64) -> bool {
        match *self {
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
    pub scheme: Scheme,
    pub search: TextEdit,
    /// The toolbar's search field has the keyboard, so the card shortcuts are its own.
    search_focused: bool,
    pub sheet: SheetState,
    pub reader: reader::Reader,
    pub counts: Counts,
    pub board: board::BoardState,
    db: Option<Db>,
    /// The window's width as the last view build saw it, for the iPhone's column pages.
    width: Cell<f32>,
    pub photos: Photos,
    theme: KitTheme,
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
            scheme: Scheme::default(),
            search: TextEdit::default(),
            search_focused: false,
            sheet: sheet_state(),
            reader: reader::Reader::default(),
            counts: Counts::default(),
            board: board::BoardState::default(),
            db: None,
            width: Cell::new(393.0),
            photos: Photos::default(),
            theme: kit::theme(),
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
            self.screen = screen;
            self.ready = Pending::Asked;
        }
    }

    pub(crate) fn focus_search(&mut self, tx: &mut Tx) {
        self.react(tx);
        tx.focus("search", true);
    }

    pub(crate) fn cycle_scheme(&mut self, tx: &mut Tx) {
        self.react(tx);
        self.scheme = self.scheme.next();
        // The Mac's native chrome follows; iOS has no override, so the view resolves the theme from the state too.
        tx.set_color_scheme(match self.scheme {
            Scheme::System => ColorScheme::System,
            Scheme::Light => ColorScheme::Light,
            Scheme::Dark => ColorScheme::Dark,
        });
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

    fn mark(&self, signpost: &str) {
        if let Some(stamps) = &self.stamps
            && let Err(e) = stamps.append(signpost, sys::now_ms())
        {
            eprintln!("lab: stamps: {e}");
        }
    }
}

pub fn view(s: &State, cx: &mut Cx<State>) -> El {
    let mut env = KitEnv::of(cx);
    match s.scheme {
        Scheme::System => {}
        Scheme::Light => env.dark = false,
        Scheme::Dark => env.dark = true,
    }
    let k = s.theme.kit(&env);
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
    let shown = s.screen != Screen::Photos || s.hello || s.photos.ready();
    if s.built.get() == Some(s.screen) && shown && s.ready.due(t) {
        sys::signpost_ready();
        s.mark("lab.ready");
        if let Some(file) = &s.footprint {
            write_footprint(file);
        }
    }
    if s.presented.due(t) {
        sys::signpost_presented();
        s.mark("lab.presented");
    }
    let awaiting = s.screen == Screen::Photos && s.photos.awaits_photo();
    let landed = s.awaiting_photo && !awaiting;
    s.awaiting_photo = awaiting;
    if awaiting || s.ready != Pending::No || s.presented != Pending::No {
        tx.wake_after(Duration::from_millis(4));
    }
    landed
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
    if variant == Variant::Lab {
        let paths = paths(&home, arm);
        match port::open_lab(&paths, args.reset) {
            Ok((db, counts)) => {
                match lab_core::photos::page(&db, 0, counts.photos) {
                    Ok(items) => s.photos = Photos::new(items, &paths.images, false),
                    Err(e) => eprintln!("lab: photos: {e}"),
                }
                s.db = Some(db);
                s.counts = counts;
                s.load_board();
            }
            Err(e) => eprintln!("lab: {e}"),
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
    App::new(spec()).with_state(state).run();
}

#[cfg(target_os = "macos")]
mod mac;
