//! The Photos screen (SPEC P1 to P6): the virtualized grid, the viewer with its zoom and filmstrip, multi-select and
//! the info panel. One layout for both targets; `State::phone` picks the Mac or the iPhone parts.

use std::{
    borrow::Cow,
    cell::Cell,
    collections::BTreeSet,
    ops::Range,
    path::Path,
    rc::Rc,
    time::{Duration, Instant},
};

use lab_core::{dataset::Manifest, photos::Photo};
use rune::{
    Cx, Drag, El, GrowthSpec, Key, KeyEvent, MagnifyEvent, Phase, ScrollPos, SurfaceFit, Tx,
    WheelEvent, col, el, row, text,
};
use rune_kit_core::Kit;

use crate::{
    Screen, State,
    motion::{self, SELECTION_SPRING},
    shell::{PHONE_BAR, SIDEBAR_WIDTH, TOOLBAR_HEIGHT, button},
    thumbs::Thumbs,
};

/// The smallest grid cell and the space between cells.
const CELL_MAC: f32 = 140.0;
const CELL_PHONE: f32 = 96.0;
const GAP_MAC: f32 = 4.0;
const GAP_PHONE: f32 = 2.0;
const PAD_MAC: f32 = 8.0;
pub const INFO_WIDTH: f32 = 260.0;
/// The filmstrip: its height, one thumbnail's side and its stride.
const STRIP: f32 = 72.0;
const THUMB: f32 = 60.0;
const STRIDE: f32 = 64.0;
/// Decoded thumbnails of visible cells that `lab.ready` waits for.
const READY: usize = 20;
/// The viewer asks for the photo at its own long edge: the core never upscales.
const FULL_EDGE: u32 = 4096;
/// A pointer travel under `SLOP` is a press on the strip, a horizontal one over `SWIPE` on the photo a step.
const SLOP: f32 = 4.0;
const SWIPE: f32 = 40.0;
const DOUBLE_CLICK: Duration = Duration::from_millis(500);

/// The viewer's zoom: points per image pixel (`None` is fit) and the pan of the image's centre.
#[derive(Debug, Clone, Copy, Default, PartialEq)]
pub struct Zoom {
    pub scale: Option<f32>,
    pub pan: [f32; 2],
}

impl Zoom {
    /// The scale that fits `image` pixels into `stage` points, and the one that shows one pixel per device pixel.
    fn limits(image: [f32; 2], stage: [f32; 2], dpr: f32) -> (f32, f32) {
        let fit = (stage[0] / image[0].max(1.0)).min(stage[1] / image[1].max(1.0));
        (fit, 1.0 / dpr)
    }

    /// The image's size in points.
    fn size(self, image: [f32; 2], stage: [f32; 2], dpr: f32) -> [f32; 2] {
        let scale = self.scale.unwrap_or(Self::limits(image, stage, dpr).0);
        [image[0] * scale, image[1] * scale]
    }

    /// The image keeps covering the middle: it pans only as far as it overhangs the stage.
    fn clamp(&mut self, image: [f32; 2], stage: [f32; 2], dpr: f32) {
        let size = self.size(image, stage, dpr);
        for i in 0..2 {
            let limit = ((size[i] - stage[i]) / 2.0).max(0.0);
            self.pan[i] = self.pan[i].clamp(-limit, limit);
        }
    }

    /// Zooms to `scale` keeping the image point under `at` (from the stage's centre) where it is. The range runs
    /// between fit and 1:1.
    fn to(&mut self, scale: f32, at: [f32; 2], image: [f32; 2], stage: [f32; 2], dpr: f32) {
        let (fit, one) = Self::limits(image, stage, dpr);
        let scale = scale.clamp(fit.min(one), fit.max(one));
        let ratio = scale / self.scale.unwrap_or(fit);
        for (pan, at) in self.pan.iter_mut().zip(at) {
            *pan = at - (at - *pan) * ratio;
        }
        self.scale = ((scale - fit).abs() > f32::EPSILON).then_some(scale);
        self.clamp(image, stage, dpr);
    }

    /// Double-click and double-tap: fit and 1:1.
    fn toggle(&mut self, at: [f32; 2], image: [f32; 2], stage: [f32; 2], dpr: f32) {
        if self.scale.is_some() {
            *self = Self::default();
        } else {
            let one = Self::limits(image, stage, dpr).1;
            self.to(one, at, image, stage, dpr);
        }
    }
}

#[derive(Default)]
pub struct Photos {
    pub items: Rc<Vec<Photo>>,
    pub thumbs: Option<Thumbs>,
    pub selected: BTreeSet<usize>,
    /// Where a shift range starts.
    anchor: usize,
    /// The photo the viewer, the info panel and the keys are on.
    pub current: usize,
    pub viewing: bool,
    /// The iPhone's Select button.
    pub select_mode: bool,
    pub info: bool,
    pub zoom: Zoom,
    /// The last single click on the stage, for the double-click.
    last_click: Option<(Instant, [f32; 2])>,
    /// Grid columns and cell side of the last view, and the viewer's stage.
    cols: Cell<usize>,
    cell_edge: Cell<u32>,
    stage: Cell<[f32; 2]>,
    /// The window's scale: device pixels per point.
    dpr: Cell<f32>,
    /// The grid rows on screen, first and one past the last.
    rows: Cell<(usize, usize)>,
    /// Where the filmstrip is scrolled to: the hand can scroll it away from the current photo.
    strip_offset: f32,
}

impl Photos {
    /// The catalogue with its files under `images`.
    pub fn new(items: Vec<Photo>, images: &Path, sync: bool) -> Self {
        Self {
            items: Rc::new(items),
            thumbs: Some(Thumbs::new(images, sync)),
            ..Self::default()
        }
    }

    /// The catalogue read from the manifest itself, for headless trees and snapshots, which open no database.
    pub fn from_manifest(manifest: &Path, images: &Path) -> Option<Self> {
        let manifest = Manifest::parse(&std::fs::read(manifest).ok()?).ok()?;
        let items = manifest
            .images
            .into_iter()
            .map(|i| Photo {
                id: i.id,
                url: i.url,
                sha256: i.sha256,
                bytes: i.bytes,
                author: i.author,
                author_url: i.author_url,
                landing_url: i.landing_url,
                licence: i.licence,
                title: i.title,
            })
            .collect();
        Some(Self::new(items, images, true))
    }

    /// `count` photos with no files, for tests and hosts without the dataset.
    pub fn placeholders(count: usize) -> Self {
        let items = (0..count)
            .map(|i| Photo {
                id: format!("p{i}"),
                url: String::new(),
                sha256: String::new(),
                bytes: 0,
                author: "Author".to_owned(),
                author_url: "https://example.com/author".to_owned(),
                landing_url: "https://example.com/photo".to_owned(),
                licence: "https://creativecommons.org/licenses/by/2.0/".to_owned(),
                title: format!("Photo {}", i + 1),
            })
            .collect();
        Self {
            items: Rc::new(items),
            ..Self::default()
        }
    }

    pub fn columns(&self) -> usize {
        self.cols.get().max(1)
    }

    /// A click on cell `i`: command toggles it, shift takes the range from the anchor, plain selects it alone. In
    /// select mode (iPhone) every tap toggles.
    pub fn select(&mut self, i: usize, shift: bool, command: bool) {
        if i >= self.items.len() {
            return;
        }
        if command || self.select_mode {
            if !self.selected.remove(&i) {
                self.selected.insert(i);
            }
            self.anchor = i;
        } else if shift {
            let (a, b) = (self.anchor.min(i), self.anchor.max(i));
            self.selected = (a..=b).collect();
        } else {
            self.selected = BTreeSet::from([i]);
            self.anchor = i;
        }
        self.current = i;
    }

    /// Moves to the photo `by` places on, as the arrows and a swipe do. True when it moved.
    pub fn step(&mut self, by: isize) -> bool {
        let last = self.items.len().saturating_sub(1);
        let next = self.current.saturating_add_signed(by).min(last);
        self.go(next)
    }

    fn go(&mut self, i: usize) -> bool {
        if i == self.current && self.selected.contains(&i) {
            return false;
        }
        self.current = i;
        if !self.select_mode {
            self.selected = BTreeSet::from([i]);
            self.anchor = i;
        }
        self.zoom = Zoom::default();
        true
    }

    /// Whether the viewer still waits for its photo: no element holds it yet, so no decode redraws by itself.
    pub fn awaits_photo(&self) -> bool {
        let Some(thumbs) = &self.thumbs else {
            return false;
        };
        self.viewing
            && self
                .items
                .get(self.current)
                .is_some_and(|p| !thumbs.settled(&p.id, FULL_EDGE))
    }

    pub fn open(&mut self, i: usize) {
        if i < self.items.len() {
            self.go(i);
            self.viewing = true;
            // What `follow` asks of the strip; its callback may report no change on a fresh one.
            self.strip_offset = i as f32 * STRIDE;
            self.zoom = Zoom::default();
        }
    }

    pub fn toggle_select_mode(&mut self) {
        self.select_mode = !self.select_mode;
        self.selected.clear();
    }

    /// The grid cells on screen.
    fn visible(&self) -> Range<usize> {
        let (first, end) = self.rows.get();
        let cols = self.columns();
        (first * cols).min(self.items.len())..(end * cols).min(self.items.len())
    }

    /// Whether the thumbnails `lab.ready` waits for are decoded: `READY` visible cells, or all of a window that shows
    /// fewer.
    /// `None` while decodes are out, `Some(false)` when this view cannot become ready.
    pub fn ready(&self) -> Option<bool> {
        let Some(thumbs) = &self.thumbs else {
            return Some(false);
        };
        if self.items.is_empty() {
            return Some(false);
        }
        let visible = self.visible();
        // Before the grid has been laid out no cell is on screen yet.
        if visible.is_empty() {
            return None;
        }
        let need = READY.min(visible.len());
        let (mut decoded, mut out) = (0, false);
        for photo in &self.items[visible] {
            match thumbs.decoded(&photo.id, self.cell_edge.get()) {
                Some(true) => decoded += 1,
                Some(false) => {}
                None => out = true,
            }
        }
        if decoded >= need {
            Some(true)
        } else {
            (!out).then_some(false)
        }
    }

    /// The natural size of the current photo in pixels, once decoded.
    fn image_size(&self) -> Option<[f32; 2]> {
        let photo = self.items.get(self.current)?;
        let pixels = self.thumbs.as_ref()?.get(&photo.id, FULL_EDGE, None);
        let (w, h) = pixels.size();
        (w > 0 && h > 0).then_some([w as f32, h as f32])
    }

    /// Double-click or double-tap on the stage at `at` points from its centre.
    pub fn toggle_zoom(&mut self, at: [f32; 2]) {
        if let Some(image) = self.image_size() {
            self.zoom
                .toggle(at, image, self.stage.get(), self.dpr.get());
        }
    }

    fn zoom_by(&mut self, factor: f32, at: [f32; 2]) {
        let Some(image) = self.image_size() else {
            return;
        };
        let (stage, dpr) = (self.stage.get(), self.dpr.get());
        let now = self.zoom.scale.unwrap_or(Zoom::limits(image, stage, dpr).0);
        self.zoom.to(now * factor, at, image, stage, dpr);
    }

    /// Whether the image is larger than the stage, so a drag pans it instead of stepping.
    fn overhangs(&self) -> bool {
        self.image_size().is_some_and(|image| {
            let stage = self.stage.get();
            let size = self.zoom.size(image, stage, self.dpr.get());
            size[0] > stage[0] + 0.5 || size[1] > stage[1] + 0.5
        })
    }
}

/// Keeps what follows the current photo on screen: the filmstrip in the viewer, the grid row otherwise.
pub fn follow(s: &State, tx: &mut Tx) {
    let p = &s.photos;
    if p.viewing {
        tx.scroll_to_instant("filmstrip", p.current as f32 * STRIDE, 0.0);
    } else {
        let cols = p.columns();
        tx.scroll_into_view(row_key(cols, p.current / cols));
    }
}

impl State {
    pub(crate) fn photo_press(&mut self, i: usize, tx: &mut Tx) {
        self.react(tx);
        if self.phone && !self.photos.select_mode {
            self.open_photo(i, tx);
        } else {
            let mods = tx.mods();
            self.photos.select(i, mods.shift, mods.cmd);
        }
    }

    pub(crate) fn open_photo(&mut self, i: usize, tx: &mut Tx) {
        self.react(tx);
        self.photos.open(i);
        // Keyboard focus without Rune's ring: the ring is not a basalt token, so it drew a green outline round the stage.
        tx.focus("viewer", false);
        follow(self, tx);
    }

    pub(crate) fn close_viewer(&mut self, tx: &mut Tx) {
        self.react(tx);
        if self.photos.viewing {
            self.photos.viewing = false;
            follow(self, tx);
        }
    }

    pub(crate) fn step_photo(&mut self, by: isize, tx: &mut Tx) {
        if self.screen == Screen::Photos && self.photos.step(by) {
            self.react(tx);
            follow(self, tx);
        }
    }

    pub(crate) fn toggle_info(&mut self, tx: &mut Tx) {
        self.react(tx);
        if self.phone {
            self.open_sheet(tx);
        } else {
            self.photos.info = !self.photos.info;
        }
    }

    pub(crate) fn actual_size(&mut self, tx: &mut Tx) {
        if self.photos.viewing {
            self.react(tx);
            self.photos.toggle_zoom([0.0, 0.0]);
        }
    }

    pub(crate) fn toggle_select(&mut self, tx: &mut Tx) {
        self.react(tx);
        self.photos.toggle_select_mode();
    }
}

/// The keys no field took: arrows step (up and down by a row in the grid), Return opens, Escape goes back.
pub fn key(s: &mut State, ev: &KeyEvent, tx: &mut Tx) -> bool {
    if s.screen != Screen::Photos || ev.mods.cmd || ev.mods.ctrl || ev.mods.alt {
        return false;
    }
    let row = if s.photos.viewing {
        0
    } else {
        s.photos.columns() as isize
    };
    match ev.key {
        Key::Left => s.step_photo(-1, tx),
        Key::Right => s.step_photo(1, tx),
        Key::Up if row > 0 => s.step_photo(-row, tx),
        Key::Down if row > 0 => s.step_photo(row, tx),
        Key::Enter if !s.photos.viewing => s.open_photo(s.photos.current, tx),
        Key::Escape if s.photos.viewing => s.close_viewer(tx),
        Key::Escape if s.photos.select_mode => s.toggle_select(tx),
        _ => return false,
    }
    true
}

/// The screen under the Mac toolbar or the iPhone's bar: the grid or the viewer, and on the Mac the info panel.
pub fn screen(s: &State, k: &Kit, cx: &mut Cx<State>) -> El {
    let (window_w, window_h) = cx.window_size();
    s.photos.dpr.set(cx.env().scale);
    if let Some(thumbs) = &s.photos.thumbs {
        thumbs.new_build();
    }
    let panel = !s.phone && s.photos.info;
    let width = if s.phone {
        window_w
    } else {
        window_w - SIDEBAR_WIDTH - if panel { INFO_WIDTH } else { 0.0 }
    };
    // The viewer and the grid name their photos by the same column count, also before the grid is built again.
    s.photos.cols.set(layout(s.phone, width).0);
    let main = if s.photos.viewing {
        let height = if s.phone {
            let [top, _, bottom, _] = cx.safe_area();
            window_h - top - bottom - PHONE_BAR - STRIP
        } else {
            window_h - TOOLBAR_HEIGHT - STRIP
        };
        if let Some(thumbs) = &s.photos.thumbs {
            thumbs.show(0..0);
        }
        viewer(s, k, [width, height])
    } else {
        grid(s, k, [width, window_h])
    };
    let mut body = row()
        .key("screen-photos")
        .w_full()
        .grow(1.0)
        .min_h(0.0)
        .child(main);
    if panel {
        body = body.child(info(s, k).w(INFO_WIDTH).h_full().fill(k.c.layer_01));
    }
    body
}

/// The cells of a row and their side, for `width` points.
fn layout(phone: bool, width: f32) -> (usize, f32, f32, f32) {
    let (min, gap, pad) = if phone {
        (CELL_PHONE, GAP_PHONE, 0.0)
    } else {
        (CELL_MAC, GAP_MAC, PAD_MAC)
    };
    let inner = (width - 2.0 * pad).max(min);
    let cols = (((inner + gap) / (min + gap)) as usize).max(1);
    let cell = (inner - (cols - 1) as f32 * gap) / cols as f32;
    (cols, cell, gap, pad)
}

fn row_key(cols: usize, row: usize) -> String {
    format!("row-{cols}-{row}")
}

fn grid(s: &State, k: &Kit, [width, height]: [f32; 2]) -> El {
    let p = &s.photos;
    let (cols, cell, gap, pad) = layout(s.phone, width);
    p.cols.set(cols);
    let edge = (cell * p.dpr.get()).ceil() as u32;
    p.cell_edge.set(edge);
    // Before the list has reported its rows, the window says how many there can be.
    if p.rows.get().1 == 0 {
        p.rows.set((0, (height / (cell + gap)).ceil() as usize));
    }
    if let Some(thumbs) = &p.thumbs {
        thumbs.show(p.visible());
    }
    let (placeholder, ring) = (k.c.layer_01, k.c.bg_accent);
    let count = p.items.len();
    let rows = col()
        .w_full()
        .growth(GrowthSpec::default())
        .virtual_rows(
            count.div_ceil(cols),
            cell + gap,
            move |_: &State, i| Cow::Owned(row_key(cols, i)),
            move |s: &State, i| {
                let cells = (i * cols..((i + 1) * cols).min(count))
                    .map(|n| thumbnail(s, n, cell, edge, placeholder, ring));
                row().w_full().h(cell + gap).gap(gap).children(cells)
            },
        )
        .on_visible_rows(move |s: &mut State, range: std::ops::Range<usize>| {
            s.photos.rows.set((range.start, range.end));
            if let Some(thumbs) = &s.photos.thumbs {
                thumbs.show(s.photos.visible());
            }
            false
        });
    col()
        .key("grid")
        .label("Photos")
        .scroll(Default::default())
        .h_full()
        .grow(1.0)
        .min_w(0.0)
        .px(pad)
        .pt(pad)
        .child(rows)
}

fn thumbnail(
    s: &State,
    i: usize,
    side: f32,
    edge: u32,
    placeholder: rune::Color,
    ring: rune::Color,
) -> El {
    let p = &s.photos;
    let photo = &p.items[i];
    let selected = p.selected.contains(&i);
    let mut cell = el()
        .key(format!("photo-{i}"))
        .role("button")
        .label(format!("Photo {} by {}", i + 1, photo.author))
        .a11y_selected(selected)
        .size(side, side)
        .fill(placeholder)
        .on_press(move |s: &mut State, tx: &mut Tx| s.photo_press(i, tx));
    if !s.phone {
        cell = cell.on_double_press(move |s: &mut State, tx: &mut Tx| s.open_photo(i, tx));
    }
    if let Some(thumbs) = &p.thumbs {
        cell = cell.pixels_fit(&thumbs.get(&photo.id, edge, Some(i)), SurfaceFit::Fill);
    }
    if selected {
        let mark = el()
            .key("selected")
            .pin(Some(0.0), Some(0.0), Some(0.0), Some(0.0))
            .border(3.0, ring);
        cell = cell.child(motion::fade(mark, SELECTION_SPRING));
    }
    motion::shared_photo(cell, p.columns(), &photo.id)
}

fn viewer(s: &State, k: &Kit, stage: [f32; 2]) -> El {
    let p = &s.photos;
    p.stage.set(stage);
    col()
        .key("viewer")
        .focusable(true)
        .h_full()
        .grow(1.0)
        .min_w(0.0)
        .child(stage_el(s, k, stage))
        .child(filmstrip(s, k, stage[0]))
}

/// The photo: pinch and scroll zoom about the pointer, a drag pans what overhangs and otherwise steps, a double-click
/// or double-tap toggles fit and 1:1.
fn stage_el(s: &State, k: &Kit, stage: [f32; 2]) -> El {
    let p = &s.photos;
    let mut out = el()
        .key("viewer-image")
        .role("img")
        .label(format!("Photo {} of {}", p.current + 1, p.items.len()))
        .w_full()
        .h(stage[1])
        .clip_rounded(0.0)
        .fill(k.c.bg_deep)
        .on_drag(|s: &mut State, d: &mut Drag, tx: &mut Tx| s.drag_photo(d, tx))
        .on_magnify(|s: &mut State, ev: MagnifyEvent, tx: &mut Tx| {
            let at = s.photos.centred(ev.x, ev.y);
            s.photos.zoom_by((1.0 + ev.delta).max(0.01), at);
            s.react(tx);
            true
        })
        .on_wheel(|s: &mut State, ev: WheelEvent, tx: &mut Tx| {
            // A two-finger touch pan arrives here too; on glass only the pinch zooms.
            if ev.touch {
                return true;
            }
            let at = s.photos.centred(ev.x, ev.y);
            s.photos.zoom_by((ev.dy * 0.01).exp(), at);
            s.react(tx);
            true
        });
    if let Some(photo) = p.items.get(p.current) {
        // Until the photo is decoded its grid thumbnail stands in, a square where there is neither.
        let pixels = p.thumbs.as_ref().and_then(|thumbs| {
            let edge = if p.image_size().is_some() {
                FULL_EDGE
            } else {
                p.cell_edge.get()
            };
            (edge > 0).then(|| thumbs.get(&photo.id, edge, None))
        });
        let image = pixels
            .as_ref()
            .map(|pixels| pixels.size())
            .filter(|&(w, h)| w > 0 && h > 0)
            .map_or([1.0, 1.0], |(w, h)| [w as f32, h as f32]);
        let size = p.zoom.size(image, stage, p.dpr.get());
        let x = (stage[0] - size[0]) / 2.0 + p.zoom.pan[0];
        let y = (stage[1] - size[1]) / 2.0 + p.zoom.pan[1];
        let mut shown = el()
            .key("viewer-photo")
            .pin(Some(x), Some(y), None, None)
            .size(size[0], size[1])
            .fill(k.c.layer_01);
        if let Some(pixels) = &pixels {
            shown = shown.pixels_fit(pixels, SurfaceFit::Fill);
        }
        out = out.child(motion::shared_photo(shown, p.columns(), &photo.id));
    }
    out
}

impl Photos {
    /// Whether this click on the stage completes a double-click. Rune's own count (`Drag::clicks`) restarts between two
    /// presses on an element that only drags, so the stage pairs them itself.
    fn second_click(&mut self, at: [f32; 2]) -> bool {
        let now = Instant::now();
        let paired = self.last_click.take().is_some_and(|(then, was)| {
            now.duration_since(then) < DOUBLE_CLICK
                && (at[0] - was[0]).hypot(at[1] - was[1]) < 2.0 * SLOP
        });
        if !paired {
            self.last_click = Some((now, at));
        }
        paired
    }

    fn centred(&self, x: f32, y: f32) -> [f32; 2] {
        let stage = self.stage.get();
        [x - stage[0] / 2.0, y - stage[1] / 2.0]
    }
}

impl State {
    fn drag_photo(&mut self, d: &mut Drag, tx: &mut Tx) {
        match d.phase {
            Phase::Down => [d.data, d.data_xy[0]] = self.photos.zoom.pan,
            Phase::Move if self.photos.overhangs() => {
                let Some(image) = self.photos.image_size() else {
                    return;
                };
                let (stage, dpr) = (self.photos.stage.get(), self.photos.dpr.get());
                self.photos.zoom.pan = [d.data + d.dx, d.data_xy[0] + d.dy];
                self.photos.zoom.clamp(image, stage, dpr);
            }
            Phase::Up if d.cancelled() => {}
            Phase::Up if d.dx.abs() < SLOP && d.dy.abs() < SLOP => {
                let at = self.photos.centred(d.x, d.y);
                if self.photos.second_click(at) {
                    self.react(tx);
                    self.photos.toggle_zoom(at);
                }
            }
            Phase::Up if !self.photos.overhangs() && d.dx.abs() > SWIPE.max(d.dy.abs()) => {
                self.step_photo(if d.dx < 0.0 { 1 } else { -1 }, tx);
            }
            _ => {}
        }
    }

    /// A press on the strip jumps to the thumbnail under it; a drag scrubs, one photo per thumbnail.
    fn drag_strip(&mut self, d: &mut Drag, tx: &mut Tx) {
        let p = &mut self.photos;
        let target = match d.phase {
            Phase::Down => {
                d.data = p.current as f32;
                return;
            }
            Phase::Up if d.cancelled() => return,
            Phase::Up if d.dx.abs() < SLOP => ((p.strip_offset + d.x - d.w / 2.0) / STRIDE).round(),
            _ => d.data - (d.dx / STRIDE).round(),
        };
        let last = p.items.len().saturating_sub(1);
        if p.go((target.max(0.0) as usize).min(last)) {
            self.react(tx);
            follow(self, tx);
        }
    }
}

/// The strip under the viewer: half a strip of space at each end, so the current photo always sits in the middle.
fn filmstrip(s: &State, k: &Kit, width: f32) -> El {
    let count = s.photos.items.len();
    let (placeholder, ring) = (k.c.layer_01, k.c.bg_accent);
    let edge = (THUMB * s.photos.dpr.get()).ceil() as u32;
    let spacer = || el().w((width - STRIDE) / 2.0).h(STRIP);
    let items = row().h(STRIP).center_y().virtual_cols(
        count,
        STRIDE,
        |_: &State, i| Cow::Owned(format!("film-{i}")),
        move |s: &State, i| {
            let p = &s.photos;
            let mut thumb = el()
                .size(THUMB, THUMB)
                .mx((STRIDE - THUMB) / 2.0)
                .fill(placeholder);
            if let (Some(thumbs), Some(photo)) = (&p.thumbs, p.items.get(i)) {
                thumb = thumb.pixels_fit(&thumbs.get(&photo.id, edge, None), SurfaceFit::Fill);
            }
            if i == p.current {
                thumb = thumb.border(2.0, ring).child(
                    el().pin(Some(0.0), Some(0.0), Some(0.0), Some(0.0))
                        .border(3.0, ring),
                );
            }
            thumb
        },
    );
    col()
        .key("filmstrip-drag")
        .label("Filmstrip")
        .w_full()
        .h(STRIP)
        .on_drag(|s: &mut State, d: &mut Drag, tx: &mut Tx| s.drag_strip(d, tx))
        .child(
            row()
                .key("filmstrip")
                .w_full()
                .h(STRIP)
                .scroll_x()
                .on_scroll_offset_state(|s: &mut State, at: ScrollPos, tx: &mut Tx| {
                    s.photos.strip_offset = at.offset[0];
                    tx.live_only();
                })
                .child(spacer())
                .child(items)
                .child(spacer()),
        )
}

/// P6: author, licence and source of the current photo, the Mac's side panel and the body of the iPhone's sheet.
pub fn info(s: &State, k: &Kit) -> El {
    let p = &s.photos;
    let mut body = col().key("info").px(16.0).py(12.0).gap(8.0);
    let Some(photo) = p.items.get(p.current) else {
        return body;
    };
    let line = |label: &str, value: String| {
        col()
            .gap(2.0)
            .child(
                text(label.to_owned())
                    .font(k.ty.small)
                    .color(k.c.text_muted),
            )
            .child(text(value).font(k.ty.body).color(k.c.text_base))
    };
    let link = |key: &'static str, label: &str, url: &str| {
        let target = url.to_owned();
        col()
            .key(key)
            .role("link")
            .label(label.to_owned())
            .focusable(true)
            .gap(2.0)
            .on_press(move |_: &mut State, tx: &mut Tx| {
                if let Err(e) = tx.open_url(&target) {
                    eprintln!("lab: {target}: {e}");
                }
            })
            .child(
                text(label.to_owned())
                    .font(k.ty.small)
                    .color(k.c.text_muted),
            )
            .child(
                text(url.to_owned())
                    .wrap()
                    .font(k.ty.small)
                    .color(k.c.text_accent),
            )
    };
    body = body
        .child(
            text(photo.title.clone())
                .wrap()
                .font(k.ty.body_medium)
                .color(k.c.text_base),
        )
        .child(line("Author", photo.author.clone()))
        .child(link("info-author", "Author page", &photo.author_url))
        .child(link("info-licence", "Licence", &photo.licence))
        .child(link("info-source", "Source", &photo.landing_url));
    body
}

/// The Mac toolbar's and the iPhone bar's buttons on this screen.
pub fn buttons(s: &State, k: &Kit) -> Vec<El> {
    let p = &s.photos;
    let mut out = Vec::new();
    if p.viewing {
        out.push(
            button(k, "back", "Back".to_owned())
                .on_press(|s: &mut State, tx: &mut Tx| s.close_viewer(tx)),
        );
    } else if s.phone {
        let label = if p.select_mode { "Done" } else { "Select" };
        out.push(
            button(k, "select", label.to_owned())
                .on_press(|s: &mut State, tx: &mut Tx| s.toggle_select(tx)),
        );
    }
    if p.viewing || !s.phone || (p.select_mode && !p.selected.is_empty()) {
        out.push(
            button(k, "info-button", "Info".to_owned())
                .on_press(|s: &mut State, tx: &mut Tx| s.toggle_info(tx)),
        );
    }
    out
}
