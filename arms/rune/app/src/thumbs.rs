//! Thumbnails from the core's RGBA entry at the pixel size they are drawn at (SPEC: Rune takes RGBA, not paths): decoded
//! on workers, visible cells first and in order, overscan after, the newest view before older ones, uploaded once per
//! photo and size. A headless run decodes where it is asked, so trees and snapshots are complete on their first frame.

use std::{
    cell::{Cell, RefCell},
    cmp::Reverse,
    collections::HashMap,
    fs,
    ops::Range,
    path::{Path, PathBuf},
    sync::{
        Arc, Condvar, Mutex, PoisonError, Weak,
        atomic::{AtomicBool, AtomicU64, AtomicUsize, Ordering},
    },
};

use rune::Pixels;

/// Decode threads: enough to keep a fling fed, few enough to leave the UI thread a core.
const WORKERS: usize = 4;
/// Requests kept: more than any window shows, so what a fling has passed is dropped.
const QUEUE: usize = 256;
/// Images kept, and how many of the oldest go once that is passed.
const CACHE: usize = 600;
const EVICT: usize = 100;
/// An edge from here on is a whole photo, not a thumbnail: a few MiB each, so only the viewer's last ones stay.
const WHOLE: u32 = 2048;
const WHOLE_CACHE: usize = 6;
/// The cell of a request that is no grid cell (the viewer and its filmstrip): always on screen.
const NO_CELL: usize = usize::MAX;

struct Slot {
    pixels: Pixels,
    file: PathBuf,
    edge: u32,
    queued: AtomicBool,
    failed: AtomicBool,
    /// The grid cell and the view build of the last request: what the queue orders by.
    cell: AtomicUsize,
    build: AtomicU64,
}

impl Slot {
    /// Reads and decodes the file into the handle; `keep` leaves the CPU copy (headless rendering reads it).
    fn decode(&self, keep: bool) {
        let image = fs::read(&self.file)
            .map_err(|e| e.to_string())
            .and_then(|bytes| {
                imageio::thumbnail_rgba(&bytes, self.edge).map_err(|e| e.to_string())
            });
        match image {
            Ok(i) if keep => self.pixels.set(i.width, i.height, i.rgba),
            Ok(i) => self.pixels.set_gpu_only(i.width, i.height, i.rgba),
            Err(e) => {
                eprintln!("lab: {}: {e}", self.file.display());
                self.failed.store(true, Ordering::Release);
            }
        }
        self.queued.store(false, Ordering::Release);
    }
}

#[derive(Default)]
struct Jobs {
    /// In the order asked for.
    list: Vec<Arc<Slot>>,
    /// The grid cells on screen now.
    visible: Range<usize>,
}

impl Jobs {
    /// Smallest first: on screen before off it, then the newest view, then the cell's place.
    fn rank(&self, slot: &Slot) -> (bool, Reverse<u64>, usize) {
        let cell = slot.cell.load(Ordering::Relaxed);
        let visible = cell == NO_CELL || self.visible.contains(&cell);
        let place = if cell == NO_CELL { 0 } else { cell };
        (!visible, Reverse(slot.build.load(Ordering::Relaxed)), place)
    }

    fn take(&mut self) -> Option<Arc<Slot>> {
        let next = (0..self.list.len()).min_by_key(|&i| self.rank(&self.list[i]))?;
        Some(self.list.remove(next))
    }
}

#[derive(Default)]
struct Queue {
    jobs: Mutex<Jobs>,
    ready: Condvar,
    closed: AtomicBool,
}

impl Queue {
    fn push(&self, slot: Arc<Slot>) {
        if slot.queued.swap(true, Ordering::AcqRel) {
            return;
        }
        let mut jobs = self.jobs.lock().unwrap_or_else(PoisonError::into_inner);
        jobs.list.push(slot);
        if jobs.list.len() > QUEUE
            && let Some(worst) = (0..jobs.list.len()).max_by_key(|&i| jobs.rank(&jobs.list[i]))
        {
            jobs.list
                .remove(worst)
                .queued
                .store(false, Ordering::Release);
        }
        self.ready.notify_one();
    }

    fn work(&self) {
        loop {
            let slot = {
                let mut jobs = self.jobs.lock().unwrap_or_else(PoisonError::into_inner);
                loop {
                    if self.closed.load(Ordering::Acquire) {
                        return;
                    }
                    if let Some(slot) = jobs.take() {
                        break slot;
                    }
                    jobs = self
                        .ready
                        .wait(jobs)
                        .unwrap_or_else(PoisonError::into_inner);
                }
            };
            slot.decode(false);
        }
    }
}

/// Photo id and decode edge to the image and when it was last asked for.
type Slots = HashMap<(String, u32), (Arc<Slot>, u64)>;

pub struct Thumbs {
    images: PathBuf,
    queue: Option<Arc<Queue>>,
    slots: RefCell<Slots>,
    clock: Cell<u64>,
    /// The view build the requests of now belong to.
    build: Cell<u64>,
}

impl Thumbs {
    /// Over the photo files in `images`; `sync` decodes on the calling thread.
    pub fn new(images: &Path, sync: bool) -> Self {
        let queue = (!sync).then(|| {
            let queue = Arc::new(Queue::default());
            for i in 0..WORKERS {
                let queue = queue.clone();
                let spawned = std::thread::Builder::new()
                    .name(format!("lab-thumbs-{i}"))
                    .spawn(move || queue.work());
                if let Err(e) = spawned {
                    eprintln!("lab: thumbnail worker: {e}");
                }
            }
            queue
        });
        Self {
            images: images.to_owned(),
            queue,
            slots: RefCell::default(),
            clock: Cell::new(0),
            build: Cell::new(0),
        }
    }

    /// A queue no worker drains, so a test takes the jobs in the order a worker would.
    #[cfg(test)]
    pub fn queued(images: &Path) -> Self {
        let mut thumbs = Self::new(images, true);
        thumbs.queue = Some(Arc::default());
        thumbs
    }

    /// Decodes the next job here and names its grid cell, `None` once the queue is empty.
    #[cfg(test)]
    pub fn work_one(&self) -> Option<Option<usize>> {
        let slot = self.queue.as_ref()?.jobs.lock().expect("jobs").take()?;
        slot.decode(true);
        let cell = slot.cell.load(Ordering::Relaxed);
        Some((cell != NO_CELL).then_some(cell))
    }

    /// The view is built anew: what it asks for goes before what older builds left queued.
    pub fn new_build(&self) {
        self.build.set(self.build.get() + 1);
    }

    /// The grid cells on screen.
    pub fn show(&self, cells: Range<usize>) {
        if let Some(queue) = &self.queue {
            queue
                .jobs
                .lock()
                .unwrap_or_else(PoisonError::into_inner)
                .visible = cells;
        }
    }

    /// The image of photo `id` with its longer edge at most `edge` pixels, asked for if it is not there yet, for grid
    /// cell `cell`. The handle draws the image once it lands.
    pub fn get(&self, id: &str, edge: u32, cell: Option<usize>) -> Pixels {
        let now = self.clock.get() + 1;
        self.clock.set(now);
        let mut slots = self.slots.borrow_mut();
        let (slot, used) = slots
            .entry((id.to_owned(), edge))
            .or_insert_with(|| (self.slot(id, edge), now));
        *used = now;
        let slot = slot.clone();
        if edge >= WHOLE {
            let whole = |e: u32| e >= WHOLE;
            while slots.keys().filter(|(_, e)| whole(*e)).count() > WHOLE_CACHE {
                let oldest = slots
                    .iter()
                    .filter(|((_, e), _)| whole(*e))
                    .min_by_key(|(_, (_, used))| *used)
                    .map(|(key, _)| key.clone());
                let Some(key) = oldest else {
                    break;
                };
                slots.remove(&key);
            }
        }
        if slots.len() > CACHE {
            let mut stamps: Vec<u64> = slots.values().map(|(_, used)| *used).collect();
            stamps.sort_unstable();
            let cut = stamps[EVICT];
            slots.retain(|_, (_, used)| *used >= cut);
        }
        drop(slots);
        slot.cell.store(cell.unwrap_or(NO_CELL), Ordering::Relaxed);
        slot.build.store(self.build.get(), Ordering::Relaxed);
        if slot.pixels.size() == (0, 0) && !slot.failed.load(Ordering::Acquire) {
            match &self.queue {
                Some(queue) => queue.push(slot.clone()),
                None => slot.decode(true),
            }
        }
        slot.pixels.clone()
    }

    /// Whether the image asked for is decoded, or never will be.
    pub fn settled(&self, id: &str, edge: u32) -> bool {
        self.decoded(id, edge).is_some()
    }

    /// `Some(true)` once the image asked for is decoded, `Some(false)` if it failed.
    pub fn decoded(&self, id: &str, edge: u32) -> Option<bool> {
        let slots = self.slots.borrow();
        let (slot, _) = slots.get(&(id.to_owned(), edge))?;
        if slot.pixels.size() != (0, 0) {
            Some(true)
        } else {
            slot.failed.load(Ordering::Acquire).then_some(false)
        }
    }

    fn slot(&self, id: &str, edge: u32) -> Arc<Slot> {
        let slot = Arc::new(Slot {
            pixels: Pixels::new(),
            file: lab_core::dataset::local_path(&self.images, id),
            edge,
            queued: AtomicBool::new(false),
            failed: AtomicBool::new(false),
            cell: AtomicUsize::new(NO_CELL),
            build: AtomicU64::new(0),
        });
        if let Some(queue) = &self.queue {
            let (queue, weak): (Weak<Queue>, Weak<Slot>) =
                (Arc::downgrade(queue), Arc::downgrade(&slot));
            // The GPU gave up the image (an eviction, a hidden window): decode it again.
            slot.pixels.on_reload(move |_| {
                if let (Some(queue), Some(slot)) = (queue.upgrade(), weak.upgrade()) {
                    queue.push(slot);
                }
            });
        }
        slot
    }
}

impl Drop for Thumbs {
    fn drop(&mut self) {
        if let Some(queue) = &self.queue {
            queue.closed.store(true, Ordering::Release);
            queue.ready.notify_all();
        }
    }
}
