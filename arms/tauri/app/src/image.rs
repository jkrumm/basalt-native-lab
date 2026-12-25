//! The one image transport (docs/spikes/tauri.md): the `lab` URI scheme serves display-size thumbnails from the core's
//! cache. The runtimes differ only in the origin form: CEF serves a scheme as `http://lab.localhost`, wry on macOS as
//! `lab://localhost`. The page asks Rust for the origin once (`thumbSrc` in `src/lab/image.ts`) and names none.

use std::{
    collections::HashSet,
    fs,
    sync::{Arc, Condvar, Mutex, MutexGuard},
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
#[derive(Debug, Clone, PartialEq, Eq, Hash)]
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

type Job = Box<dyn FnOnce(bool) + Send>;

#[derive(Default)]
struct Queue {
    /// Waiting requests, oldest first, each with the thumbnail it asks for.
    jobs: Vec<(Option<ThumbRequest>, Job)>,
    /// The thumbnails on screen, as the page last said.
    visible: HashSet<ThumbRequest>,
    closed: bool,
}

impl Queue {
    /// The newest request for a thumbnail on screen, else the newest.
    fn take(&mut self) -> Option<Job> {
        let seen =
            |key: &Option<ThumbRequest>| key.as_ref().is_some_and(|k| self.visible.contains(k));
        let at = self
            .jobs
            .iter()
            .rposition(|(key, _)| seen(key))
            .or_else(|| self.jobs.len().checked_sub(1))?;
        Some(self.jobs.remove(at).1)
    }
}

#[derive(Default)]
struct Shared {
    queue: Mutex<Queue>,
    waiting: Condvar,
}

impl Shared {
    fn lock(&self) -> MutexGuard<'_, Queue> {
        self.queue.lock().unwrap_or_else(|p| p.into_inner())
    }
}

/// A few worker threads, so a scrolling grid's burst of requests decodes in parallel without a thread per request. The
/// newest request is served first, the thumbnails on screen before the rest, and a cell that left is dropped.
pub struct Pool {
    shared: Arc<Shared>,
}

impl Pool {
    /// Starts `workers` threads.
    pub fn new(workers: usize) -> Self {
        let shared = Arc::new(Shared::default());
        for _ in 0..workers.max(1) {
            let shared = Arc::clone(&shared);
            thread::spawn(move || {
                loop {
                    let mut queue = shared.lock();
                    while queue.jobs.is_empty() && !queue.closed {
                        queue = shared
                            .waiting
                            .wait(queue)
                            .unwrap_or_else(|p| p.into_inner());
                    }
                    let next = queue.take();
                    drop(queue);
                    match next {
                        Some(job) => job(true),
                        None => break,
                    }
                }
            });
        }
        Self { shared }
    }

    /// Queues `job` for the thumbnail `key`. It runs with `true` on a worker, or with `false` once the cell has left.
    pub fn run(&self, key: Option<ThumbRequest>, job: impl FnOnce(bool) + Send + 'static) {
        self.shared.lock().jobs.push((key, Box::new(job)));
        self.shared.waiting.notify_one();
    }

    /// The page's cells of size `edge`: `mounted` still have one, `visible` are on screen. A waiting request of that
    /// size for any other photo is dropped.
    pub fn window(&self, edge: u32, mounted: Vec<String>, visible: Vec<String>) {
        let mounted: HashSet<String> = mounted.into_iter().collect();
        let mut queue = self.shared.lock();
        queue.visible = visible
            .into_iter()
            .map(|id| ThumbRequest { id, edge })
            .collect();
        let (kept, left): (Vec<_>, Vec<_>) =
            std::mem::take(&mut queue.jobs)
                .into_iter()
                .partition(|(key, _)| {
                    key.as_ref()
                        .is_none_or(|k| k.edge != edge || mounted.contains(&k.id))
                });
        queue.jobs = kept;
        drop(queue);
        for (_, job) in left {
            job(false);
        }
    }
}

impl Drop for Pool {
    fn drop(&mut self) {
        self.shared.lock().closed = true;
        self.shared.waiting.notify_all();
    }
}

/// The answer to a request the page no longer waits for.
pub fn dropped() -> Response<Vec<u8>> {
    reply(StatusCode::GONE, Vec::new())
}

#[cfg(test)]
#[path = "tests/image.rs"]
mod tests;
