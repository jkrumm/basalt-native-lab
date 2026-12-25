//! Tests of `image`.

use std::{path::Path, sync::mpsc};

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

/// A one-worker pool held at a job, so what is queued after it waits until `release` is sent.
fn held_pool() -> (Pool, mpsc::Sender<()>) {
    let pool = Pool::new(1);
    let (release, held) = mpsc::channel::<()>();
    let (started, running) = mpsc::channel();
    pool.run(None, move |_| {
        started.send(()).unwrap();
        held.recv().unwrap();
    });
    running.recv().unwrap();
    (pool, release)
}

fn request(id: &str) -> Option<ThumbRequest> {
    Some(ThumbRequest {
        id: id.into(),
        edge: 140,
    })
}

/// Queues a job per id; each reports its id and whether it was served.
fn queue(pool: &Pool, ids: &[&'static str]) -> mpsc::Receiver<(&'static str, bool)> {
    let (done, seen) = mpsc::channel();
    for &id in ids {
        let done = done.clone();
        pool.run(request(id), move |wanted| done.send((id, wanted)).unwrap());
    }
    seen
}

#[test]
fn the_newest_thumbnail_is_served_first() {
    let (pool, release) = held_pool();
    let seen = queue(&pool, &["a", "b", "c"]);
    release.send(()).unwrap();
    let got: Vec<_> = seen.iter().take(3).collect();
    assert_eq!(got, [("c", true), ("b", true), ("a", true)]);
}

#[test]
fn a_thumbnail_on_screen_goes_before_a_newer_one() {
    let (pool, release) = held_pool();
    let seen = queue(&pool, &["a", "b", "c"]);
    let all = ["a", "b", "c"].map(String::from).to_vec();
    pool.window(140, all, vec!["a".into()]);
    release.send(()).unwrap();
    let got: Vec<_> = seen.iter().take(3).collect();
    assert_eq!(got, [("a", true), ("c", true), ("b", true)]);
}

#[test]
fn a_cell_that_left_is_dropped_and_another_size_is_not() {
    let (pool, release) = held_pool();
    let seen = queue(&pool, &["a", "b"]);
    let (done, strip) = mpsc::channel();
    pool.run(
        Some(ThumbRequest {
            id: "a".into(),
            edge: 56,
        }),
        move |wanted| done.send(wanted).unwrap(),
    );
    pool.window(140, vec!["b".into()], vec![]);
    assert_eq!(seen.try_recv(), Ok(("a", false)));
    release.send(()).unwrap();
    assert!(strip.recv().unwrap());
    assert_eq!(seen.recv().unwrap(), ("b", true));
}

#[test]
fn the_pool_runs_every_job() {
    let pool = Pool::new(3);
    let (done, seen) = mpsc::channel();
    for i in 0..20 {
        let done = done.clone();
        pool.run(None, move |_| done.send(i).unwrap());
    }
    let mut got: Vec<i32> = (0..20).map(|_| seen.recv().unwrap()).collect();
    got.sort_unstable();
    assert_eq!(got, (0..20).collect::<Vec<_>>());
}
