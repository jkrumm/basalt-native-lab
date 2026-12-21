//! The one image transport (docs/spikes/tauri.md): the `lab` URI scheme serves display-size thumbnails from the core's
//! cache. The runtimes differ only in the origin form: CEF serves a scheme as `http://lab.localhost`, wry on macOS as
//! `lab://localhost`. The page asks Rust for the origin once (`thumbSrc` in `src/lab/image.ts`) and names none.

use std::{
    fs,
    sync::{Arc, Mutex, mpsc},
    thread,
};

use tauri::http::{Response, StatusCode};

use crate::state::{Engine, Lab};

/// The scheme's name.
pub const SCHEME: &str = "lab";

/// The smallest and the largest thumbnail edge the scheme serves, in device pixels.
pub const EDGE_RANGE: std::ops::RangeInclusive<u32> = 16..=4096;

/// The origin the page prefixes its image paths with, in the form `engine` can serve.
pub fn origin(engine: Engine) -> String {
    match engine {
        Engine::Wry => format!("{SCHEME}://localhost"),
        Engine::Cef => format!("http://{SCHEME}.localhost"),
    }
}

/// A parsed `/thumb/<id>/<px>`.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ThumbRequest {
    /// The photo's manifest id.
    pub id: String,
    /// The thumbnail's longer edge.
    pub edge: u32,
}

/// Reads a request path; `None` for anything that is not a thumbnail of a plausible id and size.
pub fn parse_path(path: &str) -> Option<ThumbRequest> {
    let rest = path.strip_prefix("/thumb/")?;
    let (id, edge) = rest.split_once('/')?;
    let edge: u32 = edge.parse().ok()?;
    let id_ok = !id.is_empty()
        && id
            .bytes()
            .all(|b| b.is_ascii_alphanumeric() || b == b'-' || b == b'_');
    (id_ok && EDGE_RANGE.contains(&edge)).then(|| ThumbRequest {
        id: id.to_owned(),
        edge,
    })
}

fn reply(status: StatusCode, body: Vec<u8>) -> Response<Vec<u8>> {
    Response::builder()
        .status(status)
        .header("Content-Type", "image/jpeg")
        .header("Access-Control-Allow-Origin", "*")
        .body(body)
        .unwrap_or_else(|_| Response::new(Vec::new()))
}

/// Serves `path`: the thumbnail's JPEG, 404 for an unknown photo or a path that is none, 500 for a failed decode.
pub fn serve(lab: &Lab, path: &str) -> Response<Vec<u8>> {
    let Some(request) = parse_path(path) else {
        return reply(StatusCode::NOT_FOUND, Vec::new());
    };
    let Ok(photo) = lab.with_db(|db| lab_core::photos::get(db, &request.id)) else {
        return reply(StatusCode::NOT_FOUND, Vec::new());
    };
    let source = lab_core::dataset::local_path(&lab.dataset_dir, &request.id);
    let thumb = lab
        .cache
        .thumb_path(&photo.sha256, request.edge, || fs::read(&source));
    match thumb.and_then(|file| fs::read(file).map_err(Into::into)) {
        Ok(bytes) => reply(StatusCode::OK, bytes),
        Err(e) => {
            eprintln!("lab: thumbnail {} at {}: {e}", request.id, request.edge);
            reply(StatusCode::INTERNAL_SERVER_ERROR, Vec::new())
        }
    }
}

type Job = Box<dyn FnOnce() + Send>;

/// A few worker threads, so a scrolling grid's burst of requests decodes in parallel without a thread per request.
pub struct Pool {
    jobs: mpsc::Sender<Job>,
}

impl Pool {
    /// Starts `workers` threads.
    pub fn new(workers: usize) -> Self {
        let (jobs, queue) = mpsc::channel::<Job>();
        let queue = Arc::new(Mutex::new(queue));
        for _ in 0..workers.max(1) {
            let queue = Arc::clone(&queue);
            thread::spawn(move || {
                loop {
                    let next = queue.lock().unwrap_or_else(|p| p.into_inner()).recv();
                    match next {
                        Ok(job) => job(),
                        Err(_) => break,
                    }
                }
            });
        }
        Self { jobs }
    }

    /// Runs `job` on a worker.
    pub fn run(&self, job: impl FnOnce() + Send + 'static) {
        let _ = self.jobs.send(Box::new(job));
    }
}

#[cfg(test)]
#[path = "tests/image.rs"]
mod tests;
