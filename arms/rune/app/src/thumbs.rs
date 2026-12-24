//! Thumbnails from the core's RGBA entry at the pixel size they are drawn at (SPEC: Rune takes RGBA, not paths): decoded
//! on workers, newest request first, uploaded once per photo and size. A headless run decodes where it is asked, so
//! trees and snapshots are complete on their first frame.

use std::{
    cell::{Cell, RefCell},
    collections::{HashMap, VecDeque},
    fs,
    path::{Path, PathBuf},
    sync::{
        Arc, Condvar, Mutex, PoisonError, Weak,
        atomic::{AtomicBool, Ordering},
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

struct Slot {
    pixels: Pixels,
    file: PathBuf,
    edge: u32,
    queued: AtomicBool,
    failed: AtomicBool,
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
struct Queue {
    jobs: Mutex<VecDeque<Arc<Slot>>>,
    ready: Condvar,
    closed: AtomicBool,
}

impl Queue {
    fn push(&self, slot: Arc<Slot>) {
        if slot.queued.swap(true, Ordering::AcqRel) {
            return;
        }
        let mut jobs = self.jobs.lock().unwrap_or_else(PoisonError::into_inner);
        jobs.push_back(slot);
        if jobs.len() > QUEUE
            && let Some(old) = jobs.pop_front()
        {
            old.queued.store(false, Ordering::Release);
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
                    if let Some(slot) = jobs.pop_back() {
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
        }
    }

    /// The image of photo `id` with its longer edge at most `edge` pixels, asked for if it is not there yet. The handle
    /// draws the image once it lands.
    pub fn get(&self, id: &str, edge: u32) -> Pixels {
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
        self.slots
            .borrow()
            .get(&(id.to_owned(), edge))
            .is_some_and(|(slot, _)| {
                slot.pixels.size() != (0, 0) || slot.failed.load(Ordering::Acquire)
            })
    }

    fn slot(&self, id: &str, edge: u32) -> Arc<Slot> {
        let slot = Arc::new(Slot {
            pixels: Pixels::new(),
            file: lab_core::dataset::local_path(&self.images, id),
            edge,
            queued: AtomicBool::new(false),
            failed: AtomicBool::new(false),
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
