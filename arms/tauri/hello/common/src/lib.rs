//! Shared Rust of the Tauri hello twins: one scheme handler, one URL helper, three image transports, the exit probe.
//! Both binaries call `builder` and add only their runtime; nothing here names a runtime crate.

use std::{
    io::{Read, Write},
    net::{TcpListener, TcpStream},
    sync::OnceLock,
    thread,
    time::Duration,
};

use serde::{Deserialize, Serialize};
use tauri::{AppHandle, Builder, State, ipc::Response};

static FIXTURE: &[u8] = include_bytes!("../../fixtures/fixture.jpg");
const SCHEME: &str = "lab";
const PATH: &str = "fixture.jpg";

#[derive(Clone, Copy, PartialEq, Eq)]
pub enum Engine {
    Cef,
    Wry,
}

/// How the fixture reaches the `<img>`. `SPIKE_TRANSPORT` overrides the engine default.
#[derive(Clone, Copy, PartialEq, Eq)]
enum Transport {
    /// `lab://localhost/fixture.jpg` (the macOS and Linux form)
    SchemeNative,
    /// `http://lab.localhost/fixture.jpg` (the Windows and Android form; the only one CEF can serve)
    SchemeHost,
    /// loopback HTTP server, random port and token
    Loopback,
    /// IPC bytes turned into a blob URL
    Ipc,
}

impl Transport {
    fn pick(engine: Engine) -> Self {
        match std::env::var("SPIKE_TRANSPORT").as_deref() {
            Ok("scheme-native") => Self::SchemeNative,
            Ok("scheme-host") => Self::SchemeHost,
            Ok("loopback") => Self::Loopback,
            Ok("ipc") => Self::Ipc,
            _ => match engine {
                Engine::Wry => Self::SchemeNative,
                Engine::Cef => Self::SchemeHost,
            },
        }
    }
}

struct Spike {
    transport: Transport,
    exit_after_report: bool,
    loopback: OnceLock<(u16, String)>,
}

#[derive(Serialize)]
#[serde(tag = "kind", rename_all = "lowercase")]
enum ImageSource {
    Url { url: String, form: String },
    Ipc { form: String },
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct Report {
    ok: bool,
    onload_ms: f64,
    decode_ms: f64,
    form: String,
    error: Option<String>,
}

#[tauri::command]
fn lab_image_source(spike: State<'_, Spike>) -> ImageSource {
    match spike.transport {
        Transport::SchemeNative => ImageSource::Url {
            url: format!("{SCHEME}://localhost/{PATH}"),
            form: format!("{SCHEME}://localhost"),
        },
        Transport::SchemeHost => ImageSource::Url {
            url: format!("http://{SCHEME}.localhost/{PATH}"),
            form: format!("http://{SCHEME}.localhost"),
        },
        Transport::Loopback => {
            let (port, token) = spike.loopback.get_or_init(start_loopback);
            ImageSource::Url {
                url: format!("http://127.0.0.1:{port}/{token}/{PATH}"),
                form: format!("http://127.0.0.1:{port}"),
            }
        }
        Transport::Ipc => ImageSource::Ipc { form: "ipc-blob".into() },
    }
}

#[tauri::command]
fn lab_log(message: String) {
    eprintln!("page: {message}");
}

#[tauri::command]
fn lab_image_bytes() -> Response {
    Response::new(FIXTURE.to_vec())
}

#[tauri::command]
fn lab_report(app: AppHandle, spike: State<'_, Spike>, report: Report) {
    let ms = report.onload_ms + report.decode_ms;
    if report.ok {
        println!(
            "image ok ms={ms:.1} url={} onload_ms={:.1} decode_ms={:.1}",
            report.form, report.onload_ms, report.decode_ms
        );
    } else {
        println!("image fail url={} error={}", report.form, report.error.unwrap_or_default());
    }
    if spike.exit_after_report {
        let code = if report.ok { 0 } else { 1 };
        // the runtime exit can stall on a helper process; the watchdog ends the run either way
        thread::spawn(move || {
            thread::sleep(Duration::from_secs(5));
            std::process::exit(code);
        });
        app.exit(code);
    }
}

/// Builds the app on the type-erased runtime; the caller adds `.runtime(..)` and runs it.
pub fn builder(engine: Engine) -> Builder {
    let exit_after_report = std::env::var("SPIKE_EXIT").is_ok_and(|v| v == "1");
    if exit_after_report {
        // a page that never loads must not hang the probe
        thread::spawn(|| {
            thread::sleep(Duration::from_secs(45));
            println!("image fail url=- error=timeout");
            std::process::exit(2);
        });
    }
    Builder::default()
        .manage(Spike { transport: Transport::pick(engine), exit_after_report, loopback: OnceLock::new() })
        .register_uri_scheme_protocol(SCHEME, |_ctx, request| {
            let ok = request.uri().path().trim_start_matches('/') == PATH;
            tauri::http::Response::builder()
                .status(if ok { 200 } else { 404 })
                .header("Content-Type", "image/jpeg")
                .header("Access-Control-Allow-Origin", "*")
                .body(if ok { FIXTURE.to_vec() } else { Vec::new() })
                .expect("response")
        })
        .invoke_handler(tauri::generate_handler![lab_image_source, lab_image_bytes, lab_log, lab_report])
}

fn start_loopback() -> (u16, String) {
    let mut raw = [0u8; 16];
    std::fs::File::open("/dev/urandom").and_then(|mut f| f.read_exact(&mut raw)).expect("urandom");
    let token: String = raw.iter().map(|b| format!("{b:02x}")).collect();
    let listener = TcpListener::bind("127.0.0.1:0").expect("bind loopback");
    let port = listener.local_addr().expect("addr").port();
    let expected = format!("GET /{token}/{PATH} ");
    thread::spawn(move || {
        for stream in listener.incoming().flatten() {
            let expected = expected.clone();
            thread::spawn(move || serve(stream, &expected));
        }
    });
    (port, token)
}

fn serve(mut stream: TcpStream, expected: &str) {
    let mut buf = [0u8; 2048];
    let n = stream.read(&mut buf).unwrap_or(0);
    let ok = String::from_utf8_lossy(&buf[..n]).starts_with(expected);
    let head = format!(
        "HTTP/1.1 {}\r\nContent-Type: image/jpeg\r\nContent-Length: {}\r\nAccess-Control-Allow-Origin: *\r\nConnection: close\r\n\r\n",
        if ok { "200 OK" } else { "404 Not Found" },
        if ok { FIXTURE.len() } else { 0 }
    );
    let _ = stream.write_all(head.as_bytes());
    if ok {
        let _ = stream.write_all(FIXTURE);
    }
}
