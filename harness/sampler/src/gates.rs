//! `sampler gates`: the run gates of PROTOCOL.md section 3 (AC power, Low Power Mode off, thermal state nominal, other
//! processes quiet) and, with `--session`, the session gate of docs/spikes/session.md.
//!
//! "Other processes under 5 % of one core over 10 s" is read per process: any single process other than this one, its
//! ancestors and the `top` it runs that used 5 % of a core or more over the window fails the gate and is named. The load comes
//! from `top -l 2`, whose second sample is the interval's CPU of every process on the host, not only our own.

use crate::error::{Error, Result};
use crate::parse::{self, PowerSource, TopRow};
use crate::sys;
use std::path::PathBuf;
use std::process::Command;

/// A process at or above this percent of one core over the window fails the load gate.
pub const BUSY_PCT: f64 = 5.0;

/// What the gates ask of the host: a port, with the system and the test adapter.
pub trait Host {
    /// Output of `pmset <args>`.
    fn pmset(&self, args: &[&str]) -> Result<String>;
    /// Per-process CPU over `secs`, percent of one core, excluding `exclude` pids.
    fn cpu_over(&self, secs: u64, exclude: &[i32]) -> Result<Vec<TopRow>>;
    /// Run the session gate; `Err` carries why it failed.
    fn session_check(&self) -> std::result::Result<(), String>;
}

/// Which gates run.
pub struct Opts {
    /// Also run `make session-check`.
    pub session: bool,
    /// The load window, seconds.
    pub load_secs: u64,
    /// Extra pids that do not count as "other" (the driver's own).
    pub exclude: Vec<i32>,
}

/// Run the gates in order, stopping at the first that fails; the error names it. Returns one "name: detail" line per pass.
pub fn run(host: &dyn Host, opts: &Opts) -> Result<Vec<String>> {
    let mut passed = Vec::new();

    let batt = host.pmset(&["-g", "batt"])?;
    match parse::power_source(&batt) {
        PowerSource::Ac => passed.push("power: AC power".to_string()),
        other => {
            return Err(Error::gate(
                "power",
                &format!("not on AC power ({})", other.id()),
            ));
        }
    }

    match parse::low_power_mode(&host.pmset(&["-g"])?) {
        Some(false) | None => passed.push("low-power-mode: off".to_string()),
        Some(true) => return Err(Error::gate("low-power-mode", "Low Power Mode is on")),
    }

    if let Some(line) = parse::thermal_warning(&host.pmset(&["-g", "therm"])?) {
        return Err(Error::gate("thermal", &line));
    }
    passed.push("thermal: no warning".to_string());

    let busy: Vec<TopRow> = host
        .cpu_over(opts.load_secs, &opts.exclude)?
        .into_iter()
        .filter(|r| r.cpu >= BUSY_PCT)
        .collect();
    if !busy.is_empty() {
        let names: Vec<String> = busy
            .iter()
            .take(5)
            .map(|r| format!("{} (pid {}) {:.1} %", r.command, r.pid, r.cpu))
            .collect();
        return Err(Error::gate(
            "load",
            &format!(
                "over {BUSY_PCT} % of one core in {} s: {}",
                opts.load_secs,
                names.join(", ")
            ),
        ));
    }
    passed.push(format!(
        "load: no other process at {BUSY_PCT} % of a core over {} s",
        opts.load_secs
    ));

    if opts.session {
        host.session_check()
            .map_err(|why| Error::gate("session", &why))?;
        passed.push("session: make session-check passed".to_string());
    }
    Ok(passed)
}

/// The dev host.
pub struct SystemHost {
    /// The repo root, where `make session-check` runs.
    pub repo: PathBuf,
}

fn command_text(program: &str, args: &[&str]) -> Result<String> {
    let out = Command::new(program)
        .args(args)
        .output()
        .map_err(|e| Error::usage(format!("{program}: {e}")))?;
    if !out.status.success() {
        return Err(Error::usage(format!(
            "{program} {} exited {}",
            args.join(" "),
            out.status
        )));
    }
    Ok(String::from_utf8_lossy(&out.stdout).into_owned())
}

/// This process and its ancestors: the shell and `make` that started the sampler are not "other".
fn self_and_ancestors() -> Vec<i32> {
    let mut pids = vec![std::process::id() as i32];
    while let Some(p) = pids.last().and_then(|pid| sys::proc_info(*pid)) {
        if p.ppid <= 1 || pids.contains(&p.ppid) {
            break;
        }
        pids.push(p.ppid);
    }
    pids
}

impl Host for SystemHost {
    fn pmset(&self, args: &[&str]) -> Result<String> {
        command_text("pmset", args)
    }

    fn cpu_over(&self, secs: u64, exclude: &[i32]) -> Result<Vec<TopRow>> {
        // The first sample is since boot; the second is the interval's. top's own CPU is not "other".
        let child = Command::new("top")
            .args([
                "-l",
                "2",
                "-s",
                &secs.to_string(),
                "-n",
                "20",
                "-o",
                "cpu",
                "-stats",
                "pid,command,cpu",
            ])
            .stdout(std::process::Stdio::piped())
            .stderr(std::process::Stdio::null())
            .spawn()
            .map_err(|e| Error::usage(format!("top: {e}")))?;
        let top_pid = child.id() as i32;
        let out = child.wait_with_output()?;
        let mut skip = self_and_ancestors();
        skip.push(top_pid);
        skip.extend_from_slice(exclude);
        Ok(parse::top_last_block(&String::from_utf8_lossy(&out.stdout))
            .into_iter()
            .filter(|r| !skip.contains(&r.pid))
            .collect())
    }

    fn session_check(&self) -> std::result::Result<(), String> {
        let out = Command::new("make")
            .arg("-C")
            .arg(&self.repo)
            .arg("session-check")
            .output()
            .map_err(|e| format!("make: {e}"))?;
        if out.status.success() {
            return Ok(());
        }
        let text = format!(
            "{}{}",
            String::from_utf8_lossy(&out.stdout),
            String::from_utf8_lossy(&out.stderr)
        );
        let tail: Vec<&str> = text
            .lines()
            .filter(|l| l.contains("FAIL") || l.contains("session-check"))
            .collect();
        Err(format!(
            "make session-check {}: {}",
            out.status,
            tail.join(" | ")
        ))
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::cell::Cell;

    struct Fake {
        batt: &'static str,
        pm: &'static str,
        therm: &'static str,
        rows: Vec<TopRow>,
        session: std::result::Result<(), String>,
        session_runs: Cell<u32>,
    }

    impl Fake {
        fn quiet() -> Self {
            Self {
                batt: "Now drawing from 'AC Power'",
                pm: " lowpowermode 0",
                therm: "Note: No thermal warning level has been recorded",
                rows: vec![TopRow {
                    pid: 5,
                    command: "WindowServer".into(),
                    cpu: 3.9,
                }],
                session: Ok(()),
                session_runs: Cell::new(0),
            }
        }
    }

    impl Host for Fake {
        fn pmset(&self, args: &[&str]) -> Result<String> {
            Ok(match args {
                ["-g", "batt"] => self.batt,
                ["-g", "therm"] => self.therm,
                _ => self.pm,
            }
            .to_string())
        }
        fn cpu_over(&self, _: u64, _: &[i32]) -> Result<Vec<TopRow>> {
            Ok(self.rows.clone())
        }
        fn session_check(&self) -> std::result::Result<(), String> {
            self.session_runs.set(self.session_runs.get() + 1);
            self.session.clone()
        }
    }

    fn opts(session: bool) -> Opts {
        Opts {
            session,
            load_secs: 10,
            exclude: vec![],
        }
    }

    fn failed(f: &Fake, session: bool) -> Error {
        run(f, &opts(session)).unwrap_err()
    }

    #[test]
    fn quiet_host_passes_without_the_session_gate() {
        let f = Fake::quiet();
        let lines = run(&f, &opts(false)).unwrap();
        assert_eq!(lines.len(), 4);
        assert_eq!(f.session_runs.get(), 0);
    }

    #[test]
    fn each_gate_names_itself_with_exit_3() {
        let mut f = Fake::quiet();
        f.batt = "Now drawing from 'Battery Power'";
        let e = failed(&f, false);
        assert_eq!(e.code, 3);
        assert!(e.msg.contains("power"), "{}", e.msg);

        let mut f = Fake::quiet();
        f.pm = " lowpowermode 1";
        assert!(failed(&f, false).msg.contains("low-power-mode"));

        let mut f = Fake::quiet();
        f.therm = "CPU_Speed_Limit = 80";
        assert!(failed(&f, false).msg.contains("thermal"));

        let mut f = Fake::quiet();
        f.rows.push(TopRow {
            pid: 9,
            command: "rustc".into(),
            cpu: 5.0,
        });
        let e = failed(&f, false);
        assert!(
            e.msg.contains("load") && e.msg.contains("rustc"),
            "{}",
            e.msg
        );
    }

    #[test]
    fn session_gate_runs_only_when_asked_and_names_session() {
        let mut f = Fake::quiet();
        f.session = Err("make session-check exit 2: events 0/100".into());
        assert!(run(&f, &opts(false)).is_ok());
        let e = failed(&f, true);
        assert_eq!(e.code, 3);
        assert!(
            e.msg.contains("gate session failed") && e.msg.contains("events 0/100"),
            "{}",
            e.msg
        );
        assert_eq!(f.session_runs.get(), 1);
    }

    #[test]
    fn session_gate_does_not_run_after_an_earlier_failure() {
        let mut f = Fake::quiet();
        f.pm = " lowpowermode 1";
        assert!(failed(&f, true).msg.contains("low-power-mode"));
        assert_eq!(f.session_runs.get(), 0);
    }

    #[test]
    fn session_pass_is_reported() {
        let f = Fake::quiet();
        assert!(
            run(&f, &opts(true))
                .unwrap()
                .last()
                .unwrap()
                .starts_with("session")
        );
    }
}
