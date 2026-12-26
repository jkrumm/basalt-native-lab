//! The Photos screen on headless trees: virtualization, the column count and the range selection.

use crate::thumbs::Thumbs;
use lab_rune::{Screen, State, photos::Photos, view};
use rune::{
    ElementInfo, Env, Key, KeyEvent, Runtime,
    image::pixels::{Backing, ImageAtlas, Pixels},
};

fn runtime(count: usize, size: (f32, f32)) -> Runtime<State> {
    let mut state = State::default();
    state.screen = Screen::Photos;
    state.photos = Photos::placeholders(count);
    let mut rt = Runtime::new(state, view, size, Env::new(false, 2.0));
    rt.frame(0.0);
    rt
}

fn cells(rt: &mut Runtime<State>) -> Vec<ElementInfo> {
    rt.elements()
        .into_iter()
        .filter(|e| e.key.as_deref().is_some_and(|k| k.starts_with("photo-")))
        .collect()
}

/// The cells of the first row, by the top edge of the first one.
fn first_row(rt: &mut Runtime<State>) -> usize {
    let cells = cells(rt);
    let top = cells[0].target[1];
    cells
        .iter()
        .filter(|e| (e.target[1] - top).abs() < 1.0)
        .count()
}

#[test]
fn photos_grid_virtualized() {
    let mut rt = runtime(10_000, (1280.0, 800.0));
    let mounted = cells(&mut rt).len();
    assert!(mounted > 20, "only {mounted} thumbnails mounted");
    assert!(mounted < 400, "{mounted} thumbnails mounted");
}

#[test]
fn photos_columns_follow_width() {
    let narrow = first_row(&mut runtime(100, (800.0, 800.0)));
    let wide = first_row(&mut runtime(100, (1280.0, 800.0)));
    // (width - sidebar - padding + gap) / (cell + gap), whole cells only.
    assert_eq!((narrow, wide), (4, 7));
}

/// A temporary dataset with a file (1024 x 683) for each of `count` photos.
fn dataset(name: &str, count: usize) -> (Photos, std::path::PathBuf) {
    let dir = std::env::temp_dir().join(format!("lab-rune-photos-{name}-{}", std::process::id()));
    std::fs::create_dir_all(&dir).expect("temp dir");
    let photos = Photos::placeholders(count);
    for p in photos.items.iter() {
        std::fs::write(
            dir.join(format!("{}.jpg", p.id)),
            include_bytes!("fixtures/photo.jpg"),
        )
        .expect("fixture");
    }
    (photos, dir)
}

/// The Photos screen over `photos` at the window scale `scale`, after its first frame.
fn screen(photos: Photos, scale: f32) -> Runtime<State> {
    let mut state = State::default();
    state.screen = Screen::Photos;
    state.photos = photos;
    let mut rt = Runtime::new(state, view, (1280.0, 800.0), Env::new(false, scale));
    rt.frame(0.0);
    rt
}

/// A runtime whose first 30 photos are files.
fn with_files(name: &str) -> Runtime<State> {
    let (photos, dir) = dataset(name, 30);
    screen(Photos::new(photos.items.as_ref().clone(), &dir, true), 2.0)
}

/// `count` photos under `dir` whose decodes wait until a test works them off.
fn queued(count: usize, dir: &std::path::Path) -> Photos {
    let mut photos = Photos::placeholders(count);
    photos.thumbs = Some(Thumbs::queued(dir));
    photos
}

/// The grid cells of the queued jobs, in the order a worker takes them.
fn work_off(rt: &Runtime<State>) -> Vec<usize> {
    let thumbs = rt.state.photos.thumbs.as_ref().expect("thumbnails");
    std::iter::from_fn(|| thumbs.work_one().flatten()).collect()
}

/// The indexes of the grid cells inside the window, the grid scrolled by `scroll` points.
fn on_screen(rt: &mut Runtime<State>, scroll: f32) -> Vec<usize> {
    let mut shown: Vec<usize> = cells(rt)
        .iter()
        // Positions in the tree are the unscrolled layout's.
        .filter(|e| e.target[1] - scroll < 800.0 && e.target[1] + e.target[3] - scroll > 52.0)
        .filter_map(|e| e.key.as_deref()?.strip_prefix("photo-")?.parse().ok())
        .collect();
    shown.sort_unstable();
    shown
}

fn settle(rt: &mut Runtime<State>) {
    for i in 1..20 {
        rt.frame(f64::from(i) * 0.05);
    }
}

/// The thumbnail asked for is the cell's width times the window's scale, on the grid and on the filmstrip.
#[test]
fn photos_thumb_edge_follows_scale() {
    for scale in [1.0, 2.0] {
        let (photos, dir) = dataset("edge", 30);
        let mut rt = screen(
            Photos::new(photos.items.as_ref().clone(), &dir, true),
            scale,
        );
        let cell = cells(&mut rt)[0].target[2];
        assert!(cell >= 140.0, "cell {cell}");
        let settled = |rt: &Runtime<State>, id: &str, edge: f32| {
            let thumbs = rt.state.photos.thumbs.as_ref().expect("thumbnails");
            thumbs.settled(id, edge.ceil() as u32)
        };
        assert!(settled(&rt, "p0", cell * scale), "grid at scale {scale}");
        rt.update(|s, _| s.photos.open(0));
        rt.frame(0.1);
        assert!(settled(&rt, "p1", 60.0 * scale), "strip at scale {scale}");
    }
}

/// Cells on screen decode first and in order, overscan after, and a scroll puts the new view ahead of what is queued.
#[test]
fn photos_visible_decode_first() {
    let dir = std::path::Path::new("/nonexistent");
    let mut rt = screen(queued(10_000, dir), 1.0);
    settle(&mut rt);
    let shown = on_screen(&mut rt, 0.0);
    let order = work_off(&rt);
    assert!(order.len() > shown.len(), "no overscan was asked for");
    assert_eq!(order[..shown.len()], shown[..]);

    let mut rt = screen(queued(10_000, dir), 1.0);
    settle(&mut rt);
    rt.update(|_, tx| tx.scroll_to_instant("grid", 0.0, 3000.0));
    settle(&mut rt);
    let shown = on_screen(&mut rt, 3000.0);
    assert!(shown[0] > 0, "the grid did not scroll");
    assert_eq!(work_off(&rt)[..shown.len()], shown[..]);
}

/// `lab.ready` waits for 20 decoded thumbnails, or all a smaller catalogue or window shows; a failed decode does not
/// count.
#[test]
fn photos_ready_needs_decoded() {
    for count in [30, 5] {
        let (_, dir) = dataset(&format!("ready-{count}"), count);
        let rt = screen(queued(count, &dir), 1.0);
        let thumbs = rt.state.photos.thumbs.as_ref().expect("thumbnails");
        for done in 0..count.min(20) {
            assert_eq!(rt.state.photos.ready(), None, "after {done} of {count}");
            thumbs.work_one();
        }
        assert_eq!(rt.state.photos.ready(), Some(true), "{count} photos");
    }
    let (_, dir) = dataset("ready-small", 30);
    let mut state = State::default();
    state.screen = Screen::Photos;
    state.photos = queued(30, &dir);
    let mut small = Runtime::new(state, view, (600.0, 500.0), Env::new(false, 1.0));
    small.frame(0.0);
    settle(&mut small);
    assert!(
        on_screen(&mut small, 0.0).len() < 20,
        "the window is not small"
    );
    work_off(&small);
    assert_eq!(small.state.photos.ready(), Some(true), "a small window");
    let dir = std::path::Path::new("/nonexistent");
    let items = Photos::placeholders(30).items.to_vec();
    let failed = screen(Photos::new(items, dir, true), 1.0);
    assert_eq!(failed.state.photos.ready(), Some(false), "decodes failed");
    let unopened = screen(Photos::default(), 1.0);
    assert_eq!(unopened.state.photos.ready(), Some(false), "nothing opened");
}

/// A press at frame time `t`, so two presses 0.1 s apart are a double-click.
fn click(rt: &mut Runtime<State>, x: f32, y: f32, t: f64) {
    rt.frame(t);
    rt.pointer_down(x, y);
    rt.pointer_up(x, y);
    rt.frame(t + 0.01);
}

fn centre(rt: &mut Runtime<State>, key: &str) -> (f32, f32) {
    rt.find(key).unwrap_or_else(|| panic!("no {key}"))
}

/// The journey of s06 and the arrow keys: open, 1:1 and back, scrub, step.
#[test]
fn photos_viewer_zooms_scrubs_and_steps() {
    let mut rt = with_files("viewer");
    let (x, y) = centre(&mut rt, "photo-0");
    click(&mut rt, x, y, 0.1);
    assert_eq!(rt.state.photos.selected.len(), 1);
    click(&mut rt, x, y, 0.2);
    assert!(rt.state.photos.viewing, "a double-click opens the viewer");
    rt.frame(1.0);
    let width = |rt: &mut Runtime<State>| {
        rt.elements()
            .iter()
            .find(|e| e.key.as_deref() == Some("viewer-photo"))
            .expect("photo")
            .target[2]
    };
    let fit = width(&mut rt);
    let (x, y) = centre(&mut rt, "viewer-image");
    click(&mut rt, x, y, 2.0);
    click(&mut rt, x, y, 2.1);
    rt.frame(3.0);
    let one = width(&mut rt);
    assert!(
        (one - 512.0).abs() < 1.0,
        "1:1 is 1024 px at scale 2, got {one} (fit {fit})"
    );
    click(&mut rt, x, y, 4.0);
    click(&mut rt, x, y, 4.1);
    rt.frame(5.0);
    assert!((width(&mut rt) - fit).abs() < 1.0, "back to fit");
    // Scrub: a drag from the right end of the strip to its middle moves to later photos.
    let (sx, sy) = centre(&mut rt, "filmstrip-drag");
    rt.pointer_down(sx + 400.0, sy);
    rt.pointer_move(sx + 200.0, sy);
    rt.pointer_move(sx, sy);
    rt.pointer_up(sx, sy);
    rt.frame(6.0);
    assert_eq!(rt.state.photos.current, 6);
    // A press on the strip takes the thumbnail under the pointer, also after the strip was scrolled by hand.
    let (sx, sy) = centre(&mut rt, "filmstrip-drag");
    rt.update(|_, tx| tx.scroll_to_instant("filmstrip", 16.0 * 64.0, 0.0));
    rt.frame(6.5);
    click(&mut rt, sx, sy, 6.6);
    assert_eq!(rt.state.photos.current, 16);
    rt.update(|s, tx| {
        s.photos.open(6);
        lab_rune::photos::follow(s, tx);
    });
    rt.frame(6.8);
    let press = |rt: &mut Runtime<State>, key: Key| {
        let ev = KeyEvent {
            key,
            mods: Default::default(),
        };
        rt.update(|s, tx| assert!(lab_rune::photos::key(s, &ev, tx)));
    };
    press(&mut rt, Key::Left);
    press(&mut rt, Key::Left);
    press(&mut rt, Key::Right);
    rt.frame(7.0);
    assert_eq!(rt.state.photos.current, 5);
    press(&mut rt, Key::Escape);
    assert!(!rt.state.photos.viewing);
}

#[test]
fn photos_select_range() {
    let mut p = Photos::placeholders(50);
    p.select(3, false, false);
    p.select(7, true, false);
    assert_eq!(
        p.selected.iter().copied().collect::<Vec<_>>(),
        [3, 4, 5, 6, 7]
    );
    p.select(1, true, false);
    assert_eq!(p.selected.iter().copied().collect::<Vec<_>>(), [1, 2, 3]);
    p.select(5, false, true);
    assert_eq!(p.selected.len(), 4);
    p.select(2, false, true);
    assert_eq!(p.selected.iter().copied().collect::<Vec<_>>(), [1, 3, 5]);
}

/// One frame as the GPU renderer draws it: the images in `shown` placed, their pages uploaded, the frame closed.
fn gpu_frame(atlas: &mut ImageAtlas, shown: &[Pixels]) {
    for pixels in shown {
        let (w, h) = pixels.size();
        atlas.place(pixels, [w as f32, h as f32]);
    }
    for page in 0..64 {
        atlas.drain_page_uploads(page, false, |_, _, _, _, _| {});
    }
    atlas.end_frame();
}

/// The GPU keeps the thumbnails of a resting grid: what Rune does to its atlas at rest asks the app for no decode.
#[test]
fn photos_grid_at_rest_decodes_nothing() {
    let (photos, dir) = dataset("rest", 63);
    let thumbs = Thumbs::queued(&dir);
    let images: Vec<Pixels> = photos
        .items
        .iter()
        .enumerate()
        .map(|(i, p)| thumbs.get(&p.id, 298, Some(i)))
        .collect();
    while thumbs.work_one().is_some() {}
    let mut atlas = ImageAtlas::default();
    atlas.set_backing(Backing::Gpu);
    // All rows with the overscan, then the rows on screen alone: then the window rests.
    gpu_frame(&mut atlas, &images);
    gpu_frame(&mut atlas, &images[..35]);
    for _ in 0..3 {
        atlas.rest();
        assert_eq!(thumbs.work_one(), None, "a decode was asked for at rest");
        gpu_frame(&mut atlas, &images[..35]);
        assert_eq!(thumbs.work_one(), None, "a decode was asked for after rest");
    }
    // Bytes Rune would have to ask for again are GPU-only ones, with or without a hook that answers.
    assert!(
        !images.iter().any(Pixels::needs_reload),
        "Rune asks for bytes it no longer has"
    );
}
