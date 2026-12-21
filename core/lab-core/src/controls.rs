//! The three positive controls of PROTOCOL.md section 3: stall, ballast and input delay.
//!
//! Each arm calls these from its own UI loop when launched with `--lab-control`. Sleeping goes through a
//! [`Sleeper`] so a test (or an arm's harness) can see the delays without waiting for them.

use std::time::Duration;

/// A stall blocks the next frame for this long...
pub const STALL: Duration = Duration::from_millis(40);
/// ...on every this-many-th tick.
pub const STALL_EVERY: u64 = 60;
/// The input-delay control holds the reaction back this long.
pub const INPUT_DELAY: Duration = Duration::from_millis(50);
/// The ballast control holds this many bytes (200 MiB; PROTOCOL.md asks 200 MB +/- 10 %).
pub const BALLAST_BYTES: usize = 200 * 1024 * 1024;

/// Something that can block the calling thread.
pub trait Sleeper {
    /// Blocks for `duration`.
    fn sleep(&self, duration: Duration);
}

/// The real thing.
#[derive(Debug, Default, Clone, Copy)]
pub struct ThreadSleeper;

impl Sleeper for ThreadSleeper {
    fn sleep(&self, duration: Duration) {
        std::thread::sleep(duration);
    }
}

/// The stall control: count frames with [`Stall::stall_tick`].
#[derive(Debug)]
pub struct Stall<S: Sleeper> {
    ticks: u64,
    sleeper: S,
}

impl<S: Sleeper> Stall<S> {
    /// A stall counter at tick 0.
    pub fn new(sleeper: S) -> Self {
        Self { ticks: 0, sleeper }
    }

    /// Call once per frame; sleeps [`STALL`] on every [`STALL_EVERY`]th call and returns whether it did.
    pub fn stall_tick(&mut self) -> bool {
        self.ticks += 1;
        let stalls = self.ticks.is_multiple_of(STALL_EVERY);
        if stalls {
            self.sleeper.sleep(STALL);
        }
        stalls
    }
}

/// The input-delay control: sleeps [`INPUT_DELAY`] before the caller reacts.
pub fn input_delay(sleeper: &impl Sleeper) {
    sleeper.sleep(INPUT_DELAY);
}

/// The ballast control: memory that is allocated and touched, and held until [`Ballast::clear`] or drop.
#[derive(Debug)]
pub struct Ballast {
    held: Vec<u8>,
}

impl Ballast {
    /// Holds [`BALLAST_BYTES`].
    pub fn new() -> Self {
        Self::with_bytes(BALLAST_BYTES)
    }

    /// Holds `bytes`; every byte is written, so every page is resident.
    pub fn with_bytes(bytes: usize) -> Self {
        Self {
            held: std::hint::black_box(vec![0xA5; bytes]),
        }
    }

    /// Bytes currently held.
    pub fn len(&self) -> usize {
        self.held.len()
    }

    /// Whether nothing is held.
    pub fn is_empty(&self) -> bool {
        self.held.is_empty()
    }

    /// Releases the memory.
    pub fn clear(&mut self) {
        self.held = Vec::new();
    }
}

impl Default for Ballast {
    fn default() -> Self {
        Self::new()
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::cell::RefCell;

    #[derive(Default)]
    struct Recorder(RefCell<Vec<Duration>>);

    impl Sleeper for &Recorder {
        fn sleep(&self, duration: Duration) {
            self.0.borrow_mut().push(duration);
        }
    }

    #[test]
    fn stall_sleeps_40_ms_on_every_60th_tick() {
        let recorder = Recorder::default();
        let mut stall = Stall::new(&recorder);
        let stalled: Vec<u64> = (1..=180).filter(|_| stall.stall_tick()).collect();
        assert_eq!(stalled, [60, 120, 180]);
        assert_eq!(*recorder.0.borrow(), vec![Duration::from_millis(40); 3]);
    }

    #[test]
    fn input_delay_sleeps_50_ms() {
        let recorder = Recorder::default();
        input_delay(&&recorder);
        assert_eq!(*recorder.0.borrow(), [Duration::from_millis(50)]);
    }

    #[test]
    fn ballast_holds_until_cleared() {
        let mut ballast = Ballast::with_bytes(1 << 20);
        assert_eq!(ballast.len(), 1 << 20);
        ballast.clear();
        assert!(ballast.is_empty());
    }

    #[test]
    fn the_default_ballast_is_200_mib() {
        assert_eq!(BALLAST_BYTES, 209_715_200);
    }
}
