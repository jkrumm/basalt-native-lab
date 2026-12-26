//! One probe binary for Rune: `PROBE_ITEM`, `PROBE_DIR` and `PROBE_FIXTURES` name the run. A drawn item is a view
//! rendered with Rune's headless `--snap`; a native item runs in the window app. Each item's code is in
//! `<item>/probe.rs`.

use std::path::PathBuf;

use rune::{App, AppSpec, Cx, El, Tx, col};

#[path = "deep-links/probe.rs"]
mod deep_links;
#[path = "keychain/probe.rs"]
mod keychain;
#[path = "menu-bar/probe.rs"]
mod menu_bar;
#[path = "pdf-quicklook/probe.rs"]
mod pdf_quicklook;
#[path = "shaders/probe.rs"]
mod shaders;
#[path = "share/probe.rs"]
mod share;
#[path = "text/probe.rs"]
mod text;
#[path = "video/probe.rs"]
mod video;
#[path = "wide-colour/probe.rs"]
mod wide_colour;
#[path = "windows/probe.rs"]
mod windows;

pub fn env(name: &str) -> PathBuf {
    std::env::var_os(name).map(PathBuf::from).unwrap_or_else(|| panic!("{name} is not set"))
}

pub fn fixture(name: &str) -> PathBuf {
    env("PROBE_FIXTURES").join(name)
}

pub fn item() -> String {
    env("PROBE_ITEM").to_string_lossy().into_owned()
}

/// Appends one line to `<item>/proof.txt`.
pub fn say(line: &str) {
    println!("{line}");
    let path = env("PROBE_DIR").join(item()).join("proof.txt");
    let mut all = std::fs::read_to_string(&path).unwrap_or_default();
    all.push_str(line);
    all.push('\n');
    std::fs::write(path, all).expect("write proof");
}

pub fn finish(code: i32) -> ! {
    std::process::exit(code)
}

#[derive(Default)]
pub struct State {
    pub ticks: u32,
    pub video: Option<rune::Player>,
    pub image: Option<rune::Image>,
    pub pdf: Option<rune::Image>,
    pub tray: Option<rune::Tray>,
}

fn view(s: &State, cx: &mut Cx<State>) -> El {
    let body = match item().as_str() {
        "shaders" => shaders::view(),
        "video" => video::view(s),
        "wide-colour" => wide_colour::view(s),
        "pdf-quicklook" => pdf_quicklook::view(s),
        "text" => text::view(),
        "windows" => windows::view(s, cx),
        _ => col().key("root"),
    };
    body.w_full().h_full()
}

fn init() -> State {
    let mut state = State::default();
    match item().as_str() {
        "video" => state.video = Some(video::player()),
        _ => {}
    }
    state
}

fn setup(state: &mut State, waker: rune::Waker) {
    match item().as_str() {
        "wide-colour" => wide_colour::setup(state, waker),
        "pdf-quicklook" => pdf_quicklook::setup(state, waker),
        _ => {}
    }
}

fn poll(s: &mut State, _t: f64, tx: &mut Tx) -> bool {
    s.ticks += 1;
    match item().as_str() {
        "share" => share::poll(s, tx),
        "windows" => windows::poll(s, tx),
        "menu-bar" => menu_bar::poll(s, tx),
        "deep-links" => deep_links::poll(s, tx),
        _ => false,
    }
}

fn main() {
    if item() == "keychain" {
        keychain::run();
    }
    let mut spec = AppSpec::<State>::new("Probe", (360.0, 220.0), init, view);
    spec.poll = Some(poll);
    spec.setup = Some(setup);
    let mut app = App::new(spec);
    if item() == "deep-links" {
        app = app.on_open_url(deep_links::opened);
    }
    app.run();
}
