//! The three positive controls behind one switch: at most one is on, and turning it off or over releases what it held.

use lab_core::controls::{Ballast, Sleeper, Stall, input_delay};
use std::sync::{Mutex, MutexGuard, PoisonError};

/// A positive control (PROTOCOL.md section 3).
#[derive(Debug, Clone, Copy, PartialEq, Eq, uniffi::Enum)]
pub enum Control {
    /// Every 60th `stall_tick` blocks its thread for 40 ms.
    Stall,
    /// 200 MiB held and touched while the control is on.
    Ballast,
    /// `input_delay` blocks its thread for 50 ms.
    InputDelay,
}

enum Active<S: Sleeper> {
    Off,
    Stall(Stall<S>),
    /// Only held, never read: dropping it releases the memory.
    Ballast {
        _held: Ballast,
    },
    InputDelay,
}

pub struct Controls<S: Sleeper + Copy> {
    active: Mutex<Active<S>>,
    sleeper: S,
}

impl<S: Sleeper + Copy> Controls<S> {
    pub fn new(sleeper: S) -> Self {
        Self {
            active: Mutex::new(Active::Off),
            sleeper,
        }
    }

    pub fn set(&self, control: Option<Control>) {
        let mut active = self.lock();
        // Released first, so switching from ballast to ballast never holds it twice.
        *active = Active::Off;
        *active = match control {
            None => Active::Off,
            Some(Control::Stall) => Active::Stall(Stall::new(self.sleeper)),
            Some(Control::Ballast) => Active::Ballast {
                _held: Ballast::new(),
            },
            Some(Control::InputDelay) => Active::InputDelay,
        };
    }

    pub fn stall_tick(&self) -> bool {
        match &mut *self.lock() {
            Active::Stall(stall) => stall.stall_tick(),
            _ => false,
        }
    }

    pub fn input_delay(&self) -> bool {
        let on = matches!(*self.lock(), Active::InputDelay);
        if on {
            input_delay(&self.sleeper);
        }
        on
    }

    #[cfg(test)]
    fn held_bytes(&self) -> usize {
        match &*self.lock() {
            Active::Ballast { _held } => _held.len(),
            _ => 0,
        }
    }

    fn lock(&self) -> MutexGuard<'_, Active<S>> {
        self.active.lock().unwrap_or_else(PoisonError::into_inner)
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use lab_core::controls::BALLAST_BYTES;
    use std::sync::atomic::{AtomicU64, Ordering};
    use std::time::Duration;

    #[derive(Default)]
    struct Recorder(AtomicU64);

    impl Sleeper for &Recorder {
        fn sleep(&self, duration: Duration) {
            self.0
                .fetch_add(duration.as_millis() as u64, Ordering::Relaxed);
        }
    }

    #[test]
    fn only_the_control_that_is_on_acts() {
        let recorder = Recorder::default();
        let slept = || recorder.0.swap(0, Ordering::Relaxed);
        let controls = Controls::new(&recorder);
        let stalls = || (0..120).filter(|_| controls.stall_tick()).count();

        assert_eq!((stalls(), controls.input_delay(), slept()), (0, false, 0));

        controls.set(Some(Control::Stall));
        assert_eq!((stalls(), controls.input_delay(), slept()), (2, false, 80));

        controls.set(Some(Control::InputDelay));
        assert_eq!((stalls(), controls.input_delay(), slept()), (0, true, 50));

        controls.set(None);
        assert_eq!((stalls(), controls.input_delay(), slept()), (0, false, 0));
    }

    #[test]
    fn ballast_is_held_while_it_is_on() {
        let controls = Controls::new(lab_core::controls::ThreadSleeper);
        controls.set(Some(Control::Ballast));
        assert_eq!(controls.held_bytes(), BALLAST_BYTES);
        assert!(!controls.stall_tick() && !controls.input_delay());
        controls.set(None);
        assert_eq!(controls.held_bytes(), 0);
    }
}
