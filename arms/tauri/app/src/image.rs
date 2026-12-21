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
mod tests {
    use std::path::Path;

    use super::*;
    use crate::port::Port;

    #[test]
    fn the_origin_is_the_form_each_runtime_can_serve() {
        assert_eq!(origin(Engine::Wry), "lab://localhost");
        assert_eq!(origin(Engine::Cef), "http://lab.localhost");
    }

    #[test]
    fn thumb_paths_parse_and_everything_else_does_not() {
        assert_eq!(
            parse_path("/thumb/000101475b6bc944/256"),
            Some(ThumbRequest {
                id: "000101475b6bc944".into(),
                edge: 256
            })
        );
        for bad in [
            "/",
            "/thumb/",
            "/thumb/a",
            "/thumb/a/0",
            "/thumb/a/9999",
            "/thumb/../x/64",
            "/thumb/a/b/64",
            "/img/a/64",
            "/thumb/a%2Fb/64",
        ] {
            assert_eq!(parse_path(bad), None, "{bad}");
        }
    }

    /// A lab with one photo whose file is a real JPEG, seeded from a one-image manifest.
    fn lab_with_photo(root: &Path) -> Lab {
        let images = root.join("images");
        fs::create_dir_all(&images).unwrap();
        let mut jpeg = Vec::new();
        let raster = image::RgbImage::from_fn(300, 200, |x, y| {
            image::Rgb([(x % 256) as u8, (y % 256) as u8, 90])
        });
        image::codecs::jpeg::JpegEncoder::new(&mut jpeg)
            .encode_image(&raster)
            .unwrap();
        fs::write(images.join("p1.jpg"), &jpeg).unwrap();
        let sha = lab_core::dataset::sha256_hex(&jpeg);
        let manifest = root.join("manifest.json");
        fs::write(
            &manifest,
            format!(
                r#"{{"count":1,"totalBytes":{},"images":[{{"id":"p1","url":"u","sha256":"{sha}","bytes":{},"author":"a","authorUrl":"u","landingUrl":"u","licence":"CC","title":"t"}}]}}"#,
                jpeg.len(),
                jpeg.len()
            ),
        )
        .unwrap();
        let mut lab = Lab::open(Engine::Wry, Port::default(), root).unwrap();
        lab.with_db(|_| Ok(())).unwrap();
        lab.dataset_dir = images;
        let mut db = lab_core::Db::open(&root.join("arms/tauri-wry/lab.db")).unwrap();
        lab_core::seed(&mut db, &manifest).unwrap();
        lab
    }

    #[test]
    fn a_known_photo_is_served_as_a_display_size_jpeg() {
        let root = tempfile::tempdir().unwrap();
        let lab = lab_with_photo(root.path());
        let response = serve(&lab, "/thumb/p1/100");
        assert_eq!(response.status(), StatusCode::OK);
        assert_eq!(response.body().get(..2), Some(&[0xFF, 0xD8][..]));
        let decoded = image::load_from_memory(response.body()).unwrap();
        assert_eq!(decoded.width().max(decoded.height()), 100);
    }

    #[test]
    fn an_unknown_photo_and_a_bad_path_are_404() {
        let root = tempfile::tempdir().unwrap();
        let lab = lab_with_photo(root.path());
        assert_eq!(
            serve(&lab, "/thumb/nope/100").status(),
            StatusCode::NOT_FOUND
        );
        assert_eq!(serve(&lab, "/thumb/p1/1").status(), StatusCode::NOT_FOUND);
    }

    #[test]
    fn the_pool_runs_every_job() {
        let pool = Pool::new(3);
        let (done, seen) = mpsc::channel();
        for i in 0..20 {
            let done = done.clone();
            pool.run(move || done.send(i).unwrap());
        }
        let mut got: Vec<i32> = (0..20).map(|_| seen.recv().unwrap()).collect();
        got.sort_unstable();
        assert_eq!(got, (0..20).collect::<Vec<_>>());
    }
}
