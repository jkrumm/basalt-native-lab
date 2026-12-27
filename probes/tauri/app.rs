//! One probe app for both runtimes: `probe <item> <probes/tauri dir> <fixtures dir>`. A web item runs
//! `<item>/probe.js` in the webview, a native item runs `<item>/probe.rs`; each writes `<item>/proof-<runtime>.*`.

use std::{path::PathBuf, sync::Mutex, time::Duration};

use base64::Engine as _;
use tauri::{AppHandle, Builder, Manager, RunEvent, State};

#[path = "keychain/probe.rs"]
mod keychain;
#[path = "menu-bar/probe.rs"]
mod menu_bar;
#[path = "pdf-quicklook/quicklook.rs"]
mod quicklook;
#[path = "share/probe.rs"]
mod share;
#[path = "windows/probe.rs"]
mod windows;

pub struct Probe {
    pub runtime: &'static str,
    pub item: String,
    pub dir: PathBuf,
    pub fixtures: PathBuf,
    lines: Mutex<Vec<String>>,
}

impl Probe {
    pub fn say(&self, line: impl Into<String>) {
        let line = line.into();
        println!("{line}");
        self.lines.lock().expect("lines").push(line);
    }

    pub fn png(&self, name: &str, bytes: &[u8]) {
        let path = self.dir.join(&self.item).join(format!("{name}-{}.png", self.runtime));
        std::fs::write(path, bytes).expect("write png");
    }

    pub fn finish(&self, app: &AppHandle, code: i32) {
        let path = self.dir.join(&self.item).join(format!("proof-{}.txt", self.runtime));
        std::fs::write(path, self.lines.lock().expect("lines").join("\n") + "\n").expect("write proof");
        app.exit(code);
        std::process::exit(code);
    }
}

#[tauri::command]
fn item(probe: State<'_, Probe>) -> String {
    probe.item.clone()
}

#[tauri::command]
fn report(app: AppHandle, probe: State<'_, Probe>, lines: Vec<String>, png: Option<String>, ok: bool) {
    for line in lines {
        probe.say(line);
    }
    if let Some((_, data)) = png.as_deref().and_then(|p| p.split_once(',')) {
        probe.png("proof", &base64::engine::general_purpose::STANDARD.decode(data).expect("png data"));
    }
    // The PDF item has a native half, Quick Look, which finishes the run itself.
    if probe.item == "pdf-quicklook" {
        quicklook::run(app.clone());
    } else {
        probe.finish(&app, i32::from(!ok));
    }
}

pub fn run(runtime: &'static str, builder: Builder, context: tauri::Context) {
    let mut args = std::env::args().skip(1);
    let probe = Probe {
        runtime,
        item: args.next().expect("item"),
        dir: args.next().expect("probe dir").into(),
        fixtures: args.next().expect("fixtures dir").into(),
        lines: Mutex::default(),
    };
    let app = builder
        .manage(probe)
        .invoke_handler(tauri::generate_handler![item, report])
        .setup(|app| {
            let handle = app.handle().clone();
            std::thread::spawn(move || {
                std::thread::sleep(Duration::from_secs(120));
                let probe = handle.state::<Probe>();
                probe.say("timed out after 120 s");
                probe.finish(&handle, 1);
            });
            let name = app.state::<Probe>().item.clone();
            match name.as_str() {
                "keychain" => keychain::run(app.handle()),
                "menu-bar" => menu_bar::run(app.handle())?,
                "share" => share::run(app.handle()),
                "windows" => windows::run(app.handle())?,
                _ => {}
            }
            Ok(())
        })
        .build(context)
        .expect("tauri build");
    app.run(|handle, event| {
        // Deep links arrive through tauri's own run event, with no plugin.
        if let RunEvent::Opened { urls } = event {
            let probe = handle.state::<Probe>();
            let urls: Vec<String> = urls.iter().map(ToString::to_string).collect();
            probe.say(format!("RunEvent::Opened {}", urls.join(", ")));
            probe.finish(handle, 0);
        }
    });
}
