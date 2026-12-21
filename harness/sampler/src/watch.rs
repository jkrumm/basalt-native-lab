//! `sampler watch`: one JSON line per tick with the family's summed footprint and CPU time.
//!
//! Per tick: `t_ms` on mach_continuous_time, `footprint_mib` (sum of `ri_phys_footprint` over the family's live processes),
//! `cpu_s` (sum of user + system CPU seconds over every process the family has had: a process that exits keeps its last
//! reading, so the sum never falls), `procs` (live processes in the family). Ticks fall on a fixed grid from the start, so
//! a slow tick does not shift the next. The watch ends after the requested seconds, or when the root pid is gone.

use crate::error::{Error, Result};
use crate::family::{self, Baseline, Family};
use crate::sys;
use serde::Serialize;
use std::collections::HashMap;
use std::io::Write;
use std::time::{Duration, Instant};

/// What to watch.
pub struct Opts {
    /// The root process of the arm.
    pub pid: i32,
    /// Which processes count.
    pub family: Family,
    /// Tick interval.
    pub interval: Duration,
    /// Total watch time, seconds (the last tick falls at or before it).
    pub seconds: f64,
    /// The helper baseline taken before launch (wry).
    pub baseline: Baseline,
}

/// One tick of the output.
#[derive(Serialize)]
struct Tick {
    t_ms: f64,
    footprint_mib: f64,
    cpu_s: f64,
    procs: usize,
}

fn round(x: f64, places: i32) -> f64 {
    let k = 10f64.powi(places);
    (x * k).round() / k
}

/// Watch and write one line per tick to `out`. Errors when the root pid does not exist at the first tick.
pub fn run(opts: &Opts, out: &mut dyn Write) -> Result<()> {
    if opts.interval.is_zero() {
        return Err(Error::usage("interval must be above 0 ms"));
    }
    let start = Instant::now();
    let ticks = (opts.seconds / opts.interval.as_secs_f64()).floor() as u64;
    let mut cpu_ns: HashMap<i32, u64> = HashMap::new();
    for k in 0..=ticks {
        let due = start + opts.interval * u32::try_from(k).unwrap_or(u32::MAX);
        if let Some(wait) = due.checked_duration_since(Instant::now()) {
            std::thread::sleep(wait);
        }
        let t_ms = sys::continuous_ms();
        let pids = if opts.family == Family::Single {
            vec![opts.pid]
        } else {
            family::select(opts.family, opts.pid, &sys::processes(), &opts.baseline)
        };
        let mut footprint = 0u64;
        let mut live = 0usize;
        let mut root_alive = false;
        for pid in pids {
            if let Some(u) = sys::usage(pid) {
                footprint += u.footprint_bytes;
                cpu_ns.insert(pid, u.cpu_ns);
                live += 1;
                root_alive |= pid == opts.pid;
            }
        }
        if !root_alive {
            if k == 0 {
                return Err(Error::usage(format!("pid {} does not exist", opts.pid)));
            }
            eprintln!("sampler: pid {} exited after {k} ticks", opts.pid);
            return Ok(());
        }
        let cpu_s = cpu_ns.values().sum::<u64>() as f64 / 1e9;
        let line = Tick {
            t_ms: round(t_ms, 3),
            footprint_mib: round(footprint as f64 / 1_048_576.0, 3),
            cpu_s: round(cpu_s, 6),
            procs: live,
        };
        writeln!(out, "{}", serde_json::to_string(&line)?)?;
        out.flush()?;
    }
    Ok(())
}
