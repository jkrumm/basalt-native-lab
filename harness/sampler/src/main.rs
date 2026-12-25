//! `sampler`: see harness/sampler/AGENTS.md. Exit codes: 0 ok, 1 data refused, 2 usage or I/O, 3 a gate failed.

use clap::{Parser, Subcommand};
use sampler::control::{self, ControlKind};
use sampler::error::{Error, Result};
use sampler::family::{Baseline, Family};
use sampler::gates::{self, SystemHost};
use sampler::results::{self, Record};
use sampler::{env, pack, summary, sys, watch};
use std::path::{Path, PathBuf};
use std::process::{Command, ExitCode};
use std::time::Duration;

#[derive(Parser)]
#[command(
    name = "sampler",
    version,
    about = "External sampler, run gates, env.json, results files and the campaign summary"
)]
struct Cli {
    #[command(subcommand)]
    command: Cmd,
}

#[derive(Subcommand)]
enum Cmd {
    /// Sample footprint and CPU time of a process family into a JSONL file.
    Watch {
        /// Root process of the arm.
        #[arg(long)]
        pid: i32,
        /// Which processes count: single, cef (pid and descendants) or wry (pid plus new WebKit helpers).
        #[arg(long, value_enum)]
        family: Family,
        /// Tick interval, ms.
        #[arg(long, default_value_t = 200)]
        interval_ms: u64,
        /// Watch time, seconds.
        #[arg(long)]
        seconds: f64,
        /// Output file, or - for stdout.
        #[arg(long)]
        out: PathBuf,
        /// The baseline of `sampler baseline`, taken before launch (required for wry).
        #[arg(long)]
        baseline: Option<PathBuf>,
    },
    /// List the WebKit helper processes that exist now (run before launching a wry arm).
    Baseline {
        /// Output file.
        #[arg(long)]
        out: PathBuf,
    },
    /// Check the run gates; exit 3 and name the gate that failed.
    Gates {
        /// Also run `make session-check` (agent-lane scroll and key-to-screen runs only).
        #[arg(long)]
        session: bool,
        /// Window of the load gate, seconds.
        #[arg(long, default_value_t = 10)]
        load_secs: u64,
        /// A pid that is not "other" (the driver's own), repeatable.
        #[arg(long = "exclude-pid")]
        exclude_pid: Vec<i32>,
        /// The repo root for the session gate (default: the checkout of the working directory).
        #[arg(long)]
        repo: Option<PathBuf>,
        /// The run's env file: gets gate_baseline_cpu and gate_baseline_n of this check's sample.
        #[arg(long)]
        env: Option<PathBuf>,
    },
    /// Write env.json: the environment of a run.
    Env {
        /// Output file, results/<campaign>/env/<id>.json; its stem is the id a record names.
        #[arg(long)]
        out: PathBuf,
        /// The repo root (default: the checkout of the working directory).
        #[arg(long)]
        repo: Option<PathBuf>,
        /// The core sha the arm reports, when not the checkout's.
        #[arg(long)]
        core_sha: Option<String>,
        /// Replace a top-level key: key=value, the value JSON or text (a device lane sets hw_model and display), repeatable.
        #[arg(long = "set")]
        set: Vec<String>,
    },
    /// Append one run (or a mark) to results/<campaign>/<lane>/<arm>/<kpi>.jsonl.
    Record {
        #[arg(long)]
        campaign: String,
        /// agent, owner or phone.
        #[arg(long)]
        lane: String,
        #[arg(long)]
        arm: String,
        /// A KPI id.
        #[arg(long)]
        kpi: String,
        /// Unit of the samples.
        #[arg(long)]
        unit: Option<String>,
        /// The run's samples, a JSON array.
        #[arg(long, default_value = "[]")]
        samples: String,
        /// The run's value, when not the KPI's rule over the samples.
        #[arg(long)]
        value: Option<f64>,
        /// The id of the run's env file.
        #[arg(long)]
        env: String,
        /// Explicit cell status: ok, not run, not comparable, pending or blocked.
        #[arg(long)]
        status: Option<String>,
        /// Why (required with a status other than ok and with --rejected).
        #[arg(long)]
        reason: Option<String>,
        /// The run failed a gate twice.
        #[arg(long)]
        rejected: bool,
        /// A dropped warm-up run.
        #[arg(long)]
        warmup: bool,
        /// Gates the run failed and is kept in spite of; refused for a campaign-<n> tag.
        #[arg(long)]
        gate_failed: Option<String>,
        #[arg(long, default_value = "results")]
        results: PathBuf,
    },
    /// Judge a positive control and append the verdict to controls.jsonl.
    Control {
        #[arg(long)]
        campaign: String,
        #[arg(long)]
        lane: String,
        #[arg(long)]
        arm: String,
        /// stall, ballast or input-delay.
        #[arg(long)]
        kind: String,
        /// stall: the hitches the core forced.
        #[arg(long)]
        expected: Option<f64>,
        /// ballast (MiB) and input-delay (ms): the reading without the control.
        #[arg(long)]
        baseline: Option<f64>,
        /// stall: the hitches counted; ballast and input-delay: the reading with the control.
        #[arg(long)]
        observed: f64,
        /// The id of the env file.
        #[arg(long)]
        env: String,
        #[arg(long, default_value = "results")]
        results: PathBuf,
    },
    /// Gzip a campaign's results files in place.
    Pack {
        #[arg(long)]
        campaign: String,
        #[arg(long, default_value = "results")]
        results: PathBuf,
    },
    /// Write results/<campaign>/summary.json; exit 1 when the campaign mixes core, dataset or Rune.
    ReportData {
        #[arg(long)]
        campaign: String,
        #[arg(long, default_value = "results")]
        results: PathBuf,
    },
}

fn repo_root(arg: Option<PathBuf>) -> Result<PathBuf> {
    if let Some(p) = arg {
        return Ok(p);
    }
    let out = Command::new("git")
        .args(["rev-parse", "--show-toplevel"])
        .output()
        .map_err(|e| Error::usage(format!("git: {e}")))?;
    if !out.status.success() {
        return Err(Error::usage("not in a git checkout: pass --repo"));
    }
    Ok(PathBuf::from(String::from_utf8_lossy(&out.stdout).trim()))
}

fn run(cli: Cli) -> Result<()> {
    match cli.command {
        Cmd::Watch {
            pid,
            family,
            interval_ms,
            seconds,
            out,
            baseline,
        } => {
            let baseline = match (&baseline, family) {
                (Some(p), _) => Baseline::read(p)?,
                (None, Family::Wry) => {
                    return Err(Error::usage(
                        "family wry needs --baseline: run `sampler baseline` before launching the arm",
                    ));
                }
                (None, _) => Baseline::default(),
            };
            let opts = watch::Opts {
                pid,
                family,
                interval: Duration::from_millis(interval_ms),
                seconds,
                baseline,
            };
            if out == Path::new("-") {
                watch::run(&opts, &mut std::io::stdout().lock())
            } else {
                let mut f = std::fs::File::create(&out)?;
                watch::run(&opts, &mut f)
            }
        }
        Cmd::Baseline { out } => {
            let b = Baseline::take(&sys::processes());
            std::fs::write(&out, serde_json::to_string(&b)? + "\n")?;
            println!("baseline: {} WebKit helpers listed", b.helpers.len());
            Ok(())
        }
        Cmd::Gates {
            session,
            load_secs,
            exclude_pid,
            repo,
            env,
        } => {
            // First, so an error below cannot leave the previous run's sum for this run's line.
            if let Some(file) = &env {
                env::set_gate_baseline(file, None)?;
            }
            let host = SystemHost {
                repo: repo_root(repo)?,
            };
            let opts = gates::Opts {
                session,
                load_secs,
                exclude: exclude_pid,
                baseline: gates::load_baseline()?,
            };
            let mut sampled = None;
            let verdict = gates::run(&host, &opts, &mut sampled);
            if let Some(file) = env {
                env::set_gate_baseline(&file, sampled)?;
            }
            for line in verdict? {
                println!("gate ok {line}");
            }
            Ok(())
        }
        Cmd::Env {
            out,
            repo,
            core_sha,
            set,
        } => {
            let repo = repo_root(repo)?;
            let set = set
                .iter()
                .map(|s| env::parse_set(s))
                .collect::<Result<Vec<_>>>()?;
            let mut map = env::collect(&env::Opts {
                repo: &repo,
                core_sha,
                set,
            })?;
            let id = out
                .file_stem()
                .map(|s| s.to_string_lossy().into_owned())
                .unwrap_or_default();
            map.insert("id".into(), serde_json::Value::String(id));
            if let Some(dir) = out.parent() {
                std::fs::create_dir_all(dir)?;
            }
            std::fs::write(&out, serde_json::to_string_pretty(&map)? + "\n")?;
            println!("env: {}", out.display());
            Ok(())
        }
        Cmd::Record {
            campaign,
            lane,
            arm,
            kpi,
            unit,
            samples,
            value,
            env,
            status,
            reason,
            rejected,
            warmup,
            gate_failed,
            results,
        } => {
            let samples: Vec<f64> = serde_json::from_str(&samples).map_err(|e| {
                Error::usage(format!("--samples must be a JSON array of numbers: {e}"))
            })?;
            let path = results::record(&Record {
                results: &results,
                campaign: &campaign,
                lane: &lane,
                arm: &arm,
                kpi: &kpi,
                unit: unit.as_deref(),
                samples,
                value,
                env: &env,
                status: status.as_deref(),
                reason: reason.as_deref(),
                rejected,
                warmup,
                gate_failed: gate_failed.as_deref(),
            })?;
            println!("recorded: {}", path.display());
            Ok(())
        }
        Cmd::Control {
            campaign,
            lane,
            arm,
            kind,
            expected,
            baseline,
            observed,
            env,
            results,
        } => {
            let kind = ControlKind::parse(&kind)
                .ok_or_else(|| Error::usage("--kind is stall, ballast or input-delay"))?;
            let need = |v: Option<f64>, flag: &str| {
                v.ok_or_else(|| Error::usage(format!("control {} needs --{flag}", kind.id())))
            };
            let verdict = match kind {
                ControlKind::Stall => control::stall(need(expected, "expected")?, observed),
                ControlKind::Ballast => control::ballast(need(baseline, "baseline")?, observed),
                ControlKind::InputDelay => {
                    control::input_delay(need(baseline, "baseline")?, observed)
                }
            };
            results::record_control(&results, &campaign, &lane, &arm, &verdict, &env)?;
            println!("{}", serde_json::to_string(&verdict)?);
            Ok(())
        }
        Cmd::Pack { campaign, results } => {
            println!("packed: {} files", pack::run(&results, &campaign)?);
            Ok(())
        }
        Cmd::ReportData { campaign, results } => {
            let path = summary::write(&results, &campaign)?;
            println!("report-data: {}", path.display());
            Ok(())
        }
    }
}

fn main() -> ExitCode {
    match run(Cli::parse()) {
        Ok(()) => ExitCode::SUCCESS,
        Err(e) => {
            eprintln!("sampler: {e}");
            ExitCode::from(e.code)
        }
    }
}
