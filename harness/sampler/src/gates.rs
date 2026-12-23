//! `sampler gates`: the run gates of PROTOCOL.md section 3 (AC power, Low Power Mode off, thermal state nominal, other
//! processes quiet) and, with `--session`, the session gate of docs/spikes/session.md.
//!
//! "Other processes under 5 % of one core over 10 s" is read per process: any single process other than this one, its
//! ancestors and the `top` it runs that used 5 % of a core or more over the window fails the gate and is named. The load comes
//! from `top -l 2`, whose second sample is the interval's CPU of every process on the host, not only our own.
//!
//! kernel_task and the host's named always-on processes (the baseline file, outside git; by top's command name or by
//! full command line) are not in that rule: together
//! they must stay under `BASELINE_CAP_PCT` of one core over the same window, and the sum is reported.

use crate::error::{Error, Result};
use crate::parse::{self, PowerSource, TopRow};
use crate::sys;
use std::collections::HashMap;
use std::path::PathBuf;
use std::process::Command;

/// A process at or above this percent of one core over the window fails the load gate.
pub const BUSY_PCT: f64 = 5.0;

/// kernel_task and the host's named always-on processes together stay under this, percent of one core, over the same window.
pub const BASELINE_CAP_PCT: f64 = 150.0;

/// The kernel's own process: always in the baseline, never a per-process offender.
pub const KERNEL_TASK: &str = "kernel_task";

/// top cuts a command name to this many characters; a name of exactly this length is a cut one.
const TOP_NAME_WIDTH: usize = 16;

/// What the gates ask of the host: a port, with the system and the test adapter.
pub trait Host {
    /// Output of `pmset <args>`.
    fn pmset(&self, args: &[&str]) -> Result<String>;
    /// Per-process CPU over `secs`, percent of one core, excluding `exclude` pids.
    fn cpu_over(&self, secs: u64, exclude: &[i32]) -> Result<Vec<TopRow>>;
    /// The full command line per pid; a process that has ended is absent.
    fn command_lines(&self, pids: &[i32]) -> Result<HashMap<i32, String>>;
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
    /// The baseline file's lines: command names or command-line parts of the host's always-on processes; kernel_task is
    /// always one.
    pub baseline: Vec<String>,
}

/// What the load sample of one gate run saw of the baseline: its summed CPU, percent of one core, and how many processes.
pub type BaselineLoad = (f64, usize);

/// Run the gates in order, stopping at the first that fails; the error names it. Returns one "name: detail" line per pass.
/// `sampled` gets the baseline's load as soon as the load sample is taken, whether or not a gate then fails.
pub fn run(
    host: &dyn Host,
    opts: &Opts,
    sampled: &mut Option<BaselineLoad>,
) -> Result<Vec<String>> {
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

    let rows = host.cpu_over(opts.load_secs, &opts.exclude)?;
    // Read once, and only for the processes the 5 % rule would name.
    let pids: Vec<i32> = if opts.baseline.iter().any(|e| is_command_line(e)) {
        rows.iter()
            .filter(|r| r.cpu >= BUSY_PCT && r.command != KERNEL_TASK)
            .map(|r| r.pid)
            .collect()
    } else {
        Vec::new()
    };
    let lines = if pids.is_empty() {
        HashMap::new()
    } else {
        host.command_lines(&pids)?
    };
    let (base_cpu, base_n) = baseline_sum(&rows, &opts.baseline, &lines);
    *sampled = Some((base_cpu, base_n));
    let busy: Vec<&TopRow> = rows
        .iter()
        .filter(|r| r.cpu >= BUSY_PCT && !is_baselined(r, &opts.baseline, &lines))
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
                "over {BUSY_PCT} % of one core in {} s: {}; always-on baseline {base_cpu:.1} % in {base_n} process(es)",
                opts.load_secs,
                names.join(", ")
            ),
        ));
    }
    passed.push(format!(
        "load: no other process at {BUSY_PCT} % of a core over {} s",
        opts.load_secs
    ));

    if base_cpu >= BASELINE_CAP_PCT {
        return Err(Error::gate(
            "baseline",
            &format!(
                "kernel_task and the named always-on processes ({base_n} matched) at {base_cpu:.1} % of one core over {} s, cap {BASELINE_CAP_PCT} %",
                opts.load_secs
            ),
        ));
    }
    passed.push(format!(
        "baseline: {base_cpu:.1} % of one core over {} s in {base_n} process(es), cap {BASELINE_CAP_PCT} %",
        opts.load_secs
    ));

    if opts.session {
        host.session_check()
            .map_err(|why| Error::gate("session", &why))?;
        passed.push("session: make session-check passed".to_string());
    }
    Ok(passed)
}

/// Is this row kernel_task or in the baseline? A command-line entry is looked for in the process's full command line,
/// a name entry is compared with top's name.
fn is_baselined(row: &TopRow, entries: &[String], lines: &HashMap<i32, String>) -> bool {
    row.command == KERNEL_TASK
        || entries.iter().any(|e| {
            if is_command_line(e) {
                lines.get(&row.pid).is_some_and(|l| l.contains(e.as_str()))
            } else {
                name_matches(e, &row.command)
            }
        })
}

/// A baseline line with a space or a `/` names a process by (part of) its command line.
fn is_command_line(entry: &str) -> bool {
    entry.contains([' ', '/'])
}

/// top's name may be cut to `TOP_NAME_WIDTH`.
fn name_matches(entry: &str, command: &str) -> bool {
    entry == command || (command.chars().count() == TOP_NAME_WIDTH && entry.starts_with(command))
}

/// CPU percent and process count of the baselined rows (kernel_task counts once).
pub fn baseline_sum(
    rows: &[TopRow],
    entries: &[String],
    lines: &HashMap<i32, String>,
) -> BaselineLoad {
    rows.iter()
        .filter(|r| is_baselined(r, entries, lines))
        .fold((0.0, 0), |(cpu, n), r| (cpu + r.cpu, n + 1))
}

/// `$XDG_CONFIG_HOME/basalt-native-lab/gate-baseline`, else under `~/.config`. Per host, never in git.
pub fn baseline_path() -> Option<PathBuf> {
    let config = std::env::var_os("XDG_CONFIG_HOME")
        .filter(|v| !v.is_empty())
        .map(PathBuf::from)
        .or_else(|| std::env::var_os("HOME").map(|h| PathBuf::from(h).join(".config")))?;
    Some(config.join("basalt-native-lab").join("gate-baseline"))
}

/// One command name or command-line part per line; blank lines and `#` comments are skipped.
pub fn parse_baseline(text: &str) -> Vec<String> {
    text.lines()
        .map(str::trim)
        .filter(|l| !l.is_empty() && !l.starts_with('#'))
        .map(str::to_string)
        .collect()
}

/// The lines of the baseline file. No file means none: kernel_task is excluded regardless.
pub fn load_baseline() -> Result<Vec<String>> {
    let Some(path) = baseline_path() else {
        return Ok(Vec::new());
    };
    match std::fs::read_to_string(&path) {
        Ok(text) => Ok(parse_baseline(&text)),
        Err(e) if e.kind() == std::io::ErrorKind::NotFound => Ok(Vec::new()),
        Err(e) => Err(Error::usage(format!("{}: {e}", path.display()))),
    }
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
                // Every process: a baselined one outside a top-N cut would drop out of the sum and the count.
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

    fn command_lines(&self, pids: &[i32]) -> Result<HashMap<i32, String>> {
        let list: Vec<String> = pids.iter().map(i32::to_string).collect();
        // `-ww` keeps the whole line. ps exits 1 when none of the pids is left, so the status says nothing.
        let out = Command::new("ps")
            .args(["-ww", "-o", "pid=,command=", "-p", &list.join(",")])
            .output()
            .map_err(|e| Error::usage(format!("ps: {e}")))?;
        Ok(parse::ps_command_lines(&String::from_utf8_lossy(
            &out.stdout,
        )))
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
        /// `ps -o pid=,command=` output.
        ps: &'static str,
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
                ps: "",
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
        fn command_lines(&self, pids: &[i32]) -> Result<HashMap<i32, String>> {
            let mut lines = parse::ps_command_lines(self.ps);
            lines.retain(|pid, _| pids.contains(pid));
            Ok(lines)
        }
        fn session_check(&self) -> std::result::Result<(), String> {
            self.session_runs.set(self.session_runs.get() + 1);
            self.session.clone()
        }
    }

    fn run(host: &dyn Host, opts: &Opts) -> Result<Vec<String>> {
        super::run(host, opts, &mut None)
    }

    fn opts(session: bool) -> Opts {
        Opts {
            session,
            load_secs: 10,
            exclude: vec![],
            baseline: vec![],
        }
    }

    fn failed(f: &Fake, session: bool) -> Error {
        run(f, &opts(session)).unwrap_err()
    }

    #[test]
    fn quiet_host_passes_without_the_session_gate() {
        let f = Fake::quiet();
        let lines = run(&f, &opts(false)).unwrap();
        assert_eq!(lines.len(), 5);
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

    /// The rows of a `top -l 2` sample, through the parser the sampler uses.
    fn top(body: &str) -> Vec<TopRow> {
        parse::top_last_block(&format!("PID    COMMAND          %CPU\n{body}"))
    }

    fn with_baseline(names: &[&str]) -> Opts {
        Opts {
            session: false,
            load_secs: 10,
            exclude: vec![],
            baseline: names.iter().map(|s| s.to_string()).collect(),
        }
    }

    #[test]
    fn baseline_within_cap_passes_and_reports_the_sum() {
        let mut f = Fake::quiet();
        f.rows = top("0      kernel_task      70.0\n4321   always-on-a      30.0\n");
        let lines = run(&f, &with_baseline(&["always-on-a"])).unwrap();
        assert!(
            lines.iter().any(|l| l.starts_with("baseline: 100.0")),
            "{lines:?}"
        );
    }

    #[test]
    fn baseline_over_cap_fails_naming_the_sum() {
        let mut f = Fake::quiet();
        f.rows = top("0      kernel_task      70.0\n4321   always-on-a      90.0\n");
        let e = run(&f, &with_baseline(&["always-on-a"])).unwrap_err();
        assert_eq!(e.code, 3);
        assert!(
            e.msg.contains("gate baseline failed") && e.msg.contains("160.0"),
            "{}",
            e.msg
        );
    }

    #[test]
    fn unlisted_process_at_six_percent_fails_naming_it() {
        let mut f = Fake::quiet();
        f.rows = top(
            "0      kernel_task      70.0\n4321   other-b           6.0\n4322   always-on-a     30.0\n",
        );
        let e = run(&f, &with_baseline(&["always-on-a"])).unwrap_err();
        assert!(
            e.msg.contains("load") && e.msg.contains("other-b"),
            "{}",
            e.msg
        );
    }

    #[test]
    fn without_a_baseline_file_only_kernel_task_is_excluded() {
        let mut f = Fake::quiet();
        f.rows = top("0      kernel_task      70.0\n");
        assert!(run(&f, &with_baseline(&[])).is_ok());

        let mut f = Fake::quiet();
        f.rows = top("0      kernel_task      70.0\n4321   always-on-a      30.0\n");
        let e = run(&f, &with_baseline(&[])).unwrap_err();
        assert!(
            e.msg.contains("load") && e.msg.contains("always-on-a"),
            "{}",
            e.msg
        );
    }

    #[test]
    fn a_failed_gate_still_reports_what_the_sample_saw() {
        let mut f = Fake::quiet();
        f.rows = top("0      kernel_task      70.0\n4321   other-b           6.0\n");
        let mut sampled = None;
        assert!(super::run(&f, &with_baseline(&[]), &mut sampled).is_err());
        assert_eq!(sampled, Some((70.0, 1)));
    }

    #[test]
    fn a_long_baseline_name_matches_top_cut_form() {
        assert!(name_matches("a-long-service-name", "a-long-service-n"));
        assert!(name_matches("daemon-a", "daemon-a"));
        assert!(!name_matches("daemon-ab", "daemon-a"));
    }

    #[test]
    fn baseline_file_is_one_name_per_line() {
        assert_eq!(
            parse_baseline("# host\n\n  daemon-a \ndaemon-b\n  # bun x.ts\nbun x.ts\n"),
            vec!["daemon-a", "daemon-b", "bun x.ts"]
        );
    }

    #[test]
    fn kernel_task_counts_once_even_when_listed() {
        let rows = top("0      kernel_task      70.0\n");
        assert_eq!(
            baseline_sum(&rows, &["kernel_task".to_string()], &HashMap::new()),
            (70.0, 1)
        );
    }

    const SERVICE_LINE: &str = "bun services/always-on/main.ts";
    const PS: &str = "  4321 /opt/tool/bin/bun services/always-on/main.ts --port 1\n  4322 bun test ./other.test.ts\n";

    #[test]
    fn command_line_entry_baselines_only_the_matching_process() {
        let mut f = Fake::quiet();
        f.ps = PS;
        f.rows = top("0      kernel_task      70.0\n4321   bun              30.0\n");
        let lines = run(&f, &with_baseline(&[SERVICE_LINE])).unwrap();
        assert!(
            lines
                .iter()
                .any(|l| l.starts_with("baseline: 100.0") && l.contains("in 2 process")),
            "{lines:?}"
        );

        f.rows = top(
            "0      kernel_task      70.0\n4321   bun              30.0\n4322   bun              20.0\n",
        );
        let e = run(&f, &with_baseline(&[SERVICE_LINE])).unwrap_err();
        assert!(
            e.msg.contains("gate load failed")
                && e.msg.contains("bun (pid 4322) 20.0")
                && !e.msg.contains("pid 4321")
                && e.msg.contains("baseline 100.0"),
            "{}",
            e.msg
        );
    }

    #[test]
    fn a_name_line_matches_beside_a_command_line_entry() {
        let mut f = Fake::quiet();
        f.ps = PS;
        f.rows = top("4321   bun              30.0\n4400   always-on-a      20.0\n");
        let lines = run(&f, &with_baseline(&[SERVICE_LINE, "always-on-a"])).unwrap();
        assert!(
            lines.iter().any(|l| l.starts_with("baseline: 50.0")),
            "{lines:?}"
        );
        // A name line never looks into command lines.
        f.rows = top("4322   bun              20.0\n");
        assert!(run(&f, &with_baseline(&["other.test.ts"])).is_err());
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
