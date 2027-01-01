//! The thumbnail workers: a fixed number of threads that take the newest job first, so what scrolled into view last is
//! decoded next.

use std::sync::{Arc, Condvar, Mutex, PoisonError};
use std::thread;

type Job = Box<dyn FnOnce() + Send>;

#[derive(Default)]
struct Queue {
    jobs: Vec<Job>,
    closed: bool,
}

#[derive(Default)]
struct Shared {
    queue: Mutex<Queue>,
    changed: Condvar,
}

/// A pool of worker threads over a last-in, first-out queue. Dropping it drops the jobs not yet started.
pub struct Pool {
    shared: Arc<Shared>,
}

impl Pool {
    /// A pool of `workers` threads, at least one.
    pub fn new(workers: usize) -> std::io::Result<Self> {
        let pool = Self {
            shared: Arc::default(),
        };
        for _ in 0..workers.max(1) {
            let shared = Arc::clone(&pool.shared);
            thread::Builder::new()
                .name("lab thumbnails".into())
                .spawn(move || work(&shared))?;
        }
        Ok(pool)
    }

    /// One worker per core: the width of the Swift pool arms/swift decodes on
    /// (arms/swift/LabMac/Photos/ThumbnailLoader.swift, `@concurrent`).
    pub fn per_core() -> std::io::Result<Self> {
        Self::new(thread::available_parallelism().map_or(4, usize::from))
    }

    /// Queues `job` ahead of every job still waiting. A job that nobody waits for any more has to return by itself.
    pub fn submit(&self, job: impl FnOnce() + Send + 'static) {
        let mut queue = self
            .shared
            .queue
            .lock()
            .unwrap_or_else(PoisonError::into_inner);
        queue.jobs.push(Box::new(job));
        self.shared.changed.notify_one();
    }
}

impl Drop for Pool {
    fn drop(&mut self) {
        let mut queue = self
            .shared
            .queue
            .lock()
            .unwrap_or_else(PoisonError::into_inner);
        queue.closed = true;
        queue.jobs.clear();
        self.shared.changed.notify_all();
    }
}

fn work(shared: &Shared) {
    loop {
        let mut queue = shared.queue.lock().unwrap_or_else(PoisonError::into_inner);
        let job = loop {
            if queue.closed {
                return;
            }
            if let Some(job) = queue.jobs.pop() {
                break job;
            }
            queue = shared
                .changed
                .wait(queue)
                .unwrap_or_else(PoisonError::into_inner);
        };
        drop(queue);
        // A panic costs its own job, not the worker.
        let _ = std::panic::catch_unwind(std::panic::AssertUnwindSafe(job));
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::sync::mpsc::channel;

    #[test]
    fn the_newest_job_is_taken_first() {
        let pool = Pool::new(1).unwrap();
        let (started, running) = channel();
        let (release, held) = channel::<()>();
        pool.submit(move || {
            started.send(()).unwrap();
            held.recv().unwrap();
        });
        running.recv().unwrap();
        let (done, order) = channel();
        for job in 0..3 {
            let done = done.clone();
            pool.submit(move || done.send(job).unwrap());
        }
        release.send(()).unwrap();
        assert_eq!(order.iter().take(3).collect::<Vec<_>>(), [2, 1, 0]);
    }
}
