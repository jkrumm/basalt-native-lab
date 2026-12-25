//! The results files of PROTOCOL.md section 7: `results/<campaign>/<lane>/<arm>/<kpi>.jsonl` (one line per run),
//! `controls.jsonl` beside them, and `results/<campaign>/env/<id>.json`. Each file may be plain, gzip-compressed
//! (`.gz`, what is committed) or both: a gzip file followed by new plain lines reads as one file.

use crate::control::Verdict;
use crate::error::{Error, Result};
use crate::kpi::{self, Kpi, RunRule};
use crate::stats;
use flate2::read::MultiGzDecoder;
use serde::{Deserialize, Serialize};
use std::collections::BTreeSet;
use std::fs;
use std::io::{Read, Write};
use std::path::{Path, PathBuf};

/// The file stem of the controls beside the KPI files.
pub const CONTROLS: &str = "controls";

fn is_false(b: &bool) -> bool {
    !*b
}

/// One line of a KPI file: one run, or the mark of a cell that has no run.
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct RunLine {
    /// Campaign tag.
    pub campaign: String,
    /// agent, owner or phone.
    pub lane: String,
    /// Arm id.
    pub arm: String,
    /// KPI id.
    pub kpi: String,
    /// The run's value (see [`crate::kpi::RunRule`]); null for a rejected run or a mark.
    pub value: Option<f64>,
    /// Unit of value and samples.
    #[serde(default)]
    pub unit: String,
    /// Number of samples.
    #[serde(default)]
    pub n: usize,
    /// The run's samples.
    #[serde(default)]
    pub samples: Vec<f64>,
    /// The id of the run's env file.
    pub env: String,
    /// CPU of the gate baseline over the run's gate window, percent of one core; absent where no gate ran.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub gate_baseline_cpu: Option<f64>,
    /// How many processes that sum covers.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub gate_baseline_n: Option<u64>,
    /// Explicit cell status (not run, not comparable, pending, blocked); absent or ok for a run.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub status: Option<String>,
    /// Why, for a status or a rejected run.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub reason: Option<String>,
    /// A run that failed a gate twice; the Report lists it, the statistics skip it.
    #[serde(default, skip_serializing_if = "is_false")]
    pub rejected: bool,
    /// A dropped warm-up run (the first 2 launches); kept for the record, skipped by the statistics.
    #[serde(default, skip_serializing_if = "is_false")]
    pub warmup: bool,
    /// The gates a snapshot's run failed and was kept in spite of.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub gate_failed: Option<String>,
}

/// True for an official campaign tag, `campaign-<n>` (PROTOCOL.md section 3). Anything else is a snapshot.
pub fn official(campaign: &str) -> bool {
    campaign
        .strip_prefix("campaign-")
        .is_some_and(|n| !n.is_empty() && n.bytes().all(|b| b.is_ascii_digit()))
}

/// A control line: the verdict and the env it ran in.
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct ControlLine {
    /// The verdict.
    #[serde(flatten)]
    pub verdict: Verdict,
    /// The id of the env file.
    pub env: String,
}

/// True for a path-safe name: letters, digits, `.`, `_`, `-`, not starting with a dot.
pub fn safe_name(s: &str) -> bool {
    !s.is_empty()
        && !s.starts_with('.')
        && s.chars()
            .all(|c| c.is_ascii_alphanumeric() || matches!(c, '.' | '_' | '-'))
}

fn check_name(what: &str, s: &str) -> Result<()> {
    if safe_name(s) {
        Ok(())
    } else {
        Err(Error::usage(format!(
            "{what} \"{s}\" must be letters, digits, '.', '_' or '-'"
        )))
    }
}

/// The plain path of a file stem: `<results>/<campaign>/<lane>/<arm>/<stem>.jsonl`.
pub fn cell_path(results: &Path, campaign: &str, lane: &str, arm: &str, stem: &str) -> PathBuf {
    results
        .join(campaign)
        .join(lane)
        .join(arm)
        .join(format!("{stem}.jsonl"))
}

/// The plain path of an env file.
pub fn env_path(results: &Path, campaign: &str, id: &str) -> PathBuf {
    results
        .join(campaign)
        .join("env")
        .join(format!("{id}.json"))
}

fn gz_of(path: &Path) -> PathBuf {
    let mut s = path.as_os_str().to_os_string();
    s.push(".gz");
    PathBuf::from(s)
}

/// Read a file that may exist as `<path>.gz`, as `<path>`, or as both (gzip first). `None` when neither exists.
pub fn read_joined(path: &Path) -> Result<Option<String>> {
    let mut text = String::new();
    let mut found = false;
    let gz = gz_of(path);
    if gz.exists() {
        MultiGzDecoder::new(fs::File::open(&gz)?)
            .read_to_string(&mut text)
            .map_err(|e| Error::usage(format!("{}: {e}", gz.display())))?;
        found = true;
    }
    if path.exists() {
        text.push_str(&fs::read_to_string(path)?);
        found = true;
    }
    Ok(found.then_some(text))
}

/// The value of one run from its samples under the KPI's rule.
pub fn run_value(kpi: &Kpi, samples: &[f64]) -> Option<f64> {
    match kpi.rule {
        RunRule::Median => stats::median(samples),
        RunRule::P95 => stats::p95(samples),
    }
}

/// What `sampler record` was asked to write.
pub struct Record<'a> {
    /// Results directory.
    pub results: &'a Path,
    /// Campaign tag.
    pub campaign: &'a str,
    /// Lane.
    pub lane: &'a str,
    /// Arm id.
    pub arm: &'a str,
    /// KPI id.
    pub kpi: &'a str,
    /// Unit of the samples.
    pub unit: Option<&'a str>,
    /// The run's samples.
    pub samples: Vec<f64>,
    /// The run's value when the caller computed it; else from the samples.
    pub value: Option<f64>,
    /// The env file's id.
    pub env: &'a str,
    /// Explicit status.
    pub status: Option<&'a str>,
    /// Why.
    pub reason: Option<&'a str>,
    /// A gate-rejected run.
    pub rejected: bool,
    /// A dropped warm-up run.
    pub warmup: bool,
    /// Failed gates of a run that is kept: a snapshot's only.
    pub gate_failed: Option<&'a str>,
}

/// Check the env exists in the campaign.
pub fn require_env(results: &Path, campaign: &str, id: &str) -> Result<()> {
    check_name("env id", id)?;
    let p = env_path(results, campaign, id);
    if p.exists() || gz_of(&p).exists() {
        Ok(())
    } else {
        Err(Error::usage(format!(
            "env \"{id}\" not found: run sampler env --out {}",
            p.display()
        )))
    }
}

/// The gate's baseline fields of an env file.
fn gate_baseline(results: &Path, campaign: &str, id: &str) -> Result<(Option<f64>, Option<u64>)> {
    let path = env_path(results, campaign, id);
    let text = read_joined(&path)?.unwrap_or_default();
    // A packed env rewritten since reads as two documents: the last one is current.
    let Some(env) = serde_json::Deserializer::from_str(&text)
        .into_iter::<serde_json::Value>()
        .last()
    else {
        return Ok((None, None));
    };
    let env = env.map_err(|e| Error::usage(format!("{}: {e}", path.display())))?;
    Ok((
        env["gate_baseline_cpu"].as_f64(),
        env["gate_baseline_n"].as_u64(),
    ))
}

/// Append one line to `<kpi>.jsonl`; returns the file written.
pub fn record(r: &Record) -> Result<PathBuf> {
    check_name("campaign", r.campaign)?;
    check_name("arm", r.arm)?;
    if !kpi::LANES.contains(&r.lane) {
        return Err(Error::usage(format!(
            "lane \"{}\" is not one of {}",
            r.lane,
            kpi::LANES.join(", ")
        )));
    }
    let k = kpi::find(r.kpi).ok_or_else(|| Error::usage(format!("unknown kpi \"{}\"", r.kpi)))?;
    if let Some(s) = r.status
        && !kpi::STATUSES.contains(&s)
    {
        return Err(Error::usage(format!(
            "status \"{s}\" is not one of {}",
            kpi::STATUSES.join(", ")
        )));
    }
    if r.gate_failed.is_some() && official(r.campaign) {
        return Err(Error::usage(format!(
            "{} is an official campaign: a run that failed a gate is rejected",
            r.campaign
        )));
    }
    require_env(r.results, r.campaign, r.env)?;
    let is_mark = r.rejected || r.status.is_some_and(|s| s != "ok");
    if is_mark && r.reason.is_none() {
        return Err(Error::usage(
            "a rejected run or a status other than ok needs --reason",
        ));
    }
    if r.samples
        .iter()
        .chain(r.value.iter())
        .any(|v| !v.is_finite())
    {
        return Err(Error::usage("samples and value must be finite numbers"));
    }
    let value = if r.rejected {
        None
    } else {
        r.value.or_else(|| run_value(k, &r.samples))
    };
    if !is_mark && value.is_none() {
        return Err(Error::usage("a run needs --samples (or --value)"));
    }
    let unit = match r.unit {
        Some(u) => u.to_string(),
        None if is_mark => String::new(),
        None => return Err(Error::usage("a run needs --unit")),
    };
    let mut line = RunLine {
        campaign: r.campaign.into(),
        lane: r.lane.into(),
        arm: r.arm.into(),
        kpi: r.kpi.into(),
        value,
        unit,
        n: r.samples.len(),
        samples: r.samples.clone(),
        env: r.env.into(),
        gate_baseline_cpu: None,
        gate_baseline_n: None,
        status: r.status.filter(|s| *s != "ok").map(str::to_string),
        reason: r.reason.map(str::to_string),
        rejected: r.rejected,
        warmup: r.warmup,
        gate_failed: r.gate_failed.map(str::to_string),
    };
    // A mark is no run: it must not inherit the sum of the run its env file last gated.
    if !is_mark || r.rejected {
        let (cpu, n) = gate_baseline(r.results, r.campaign, r.env)?;
        line.gate_baseline_cpu = cpu;
        line.gate_baseline_n = n;
    }
    append_line(
        &cell_path(r.results, r.campaign, r.lane, r.arm, r.kpi),
        &serde_json::to_string(&line)?,
    )
}

/// Append a verdict to `controls.jsonl` of the arm and lane.
pub fn record_control(
    results: &Path,
    campaign: &str,
    lane: &str,
    arm: &str,
    verdict: &Verdict,
    env: &str,
) -> Result<PathBuf> {
    check_name("campaign", campaign)?;
    check_name("arm", arm)?;
    if !kpi::LANES.contains(&lane) {
        return Err(Error::usage(format!(
            "lane \"{lane}\" is not one of {}",
            kpi::LANES.join(", ")
        )));
    }
    require_env(results, campaign, env)?;
    let line = ControlLine {
        verdict: verdict.clone(),
        env: env.to_string(),
    };
    append_line(
        &cell_path(results, campaign, lane, arm, CONTROLS),
        &serde_json::to_string(&line)?,
    )
}

fn append_line(path: &Path, line: &str) -> Result<PathBuf> {
    if let Some(dir) = path.parent() {
        fs::create_dir_all(dir)?;
    }
    let mut f = fs::OpenOptions::new()
        .create(true)
        .append(true)
        .open(path)?;
    writeln!(f, "{line}")?;
    Ok(path.to_path_buf())
}

/// The sorted stems of the `.jsonl` and `.jsonl.gz` files in a directory.
pub fn stems(dir: &Path) -> Result<BTreeSet<String>> {
    let mut out = BTreeSet::new();
    for e in fs::read_dir(dir)? {
        let name = e?.file_name().to_string_lossy().into_owned();
        if let Some(s) = name
            .strip_suffix(".jsonl.gz")
            .or_else(|| name.strip_suffix(".jsonl"))
        {
            out.insert(s.to_string());
        }
    }
    Ok(out)
}

/// The sorted subdirectory names of a directory.
pub fn subdirs(dir: &Path) -> Result<Vec<String>> {
    let mut out = Vec::new();
    for e in fs::read_dir(dir)? {
        let e = e?;
        if e.file_type()?.is_dir() {
            out.push(e.file_name().to_string_lossy().into_owned());
        }
    }
    out.sort();
    Ok(out)
}

/// Parse the lines of a JSONL text, naming the file and line on an error.
pub fn parse_lines<T: for<'de> Deserialize<'de>>(text: &str, what: &Path) -> Result<Vec<T>> {
    text.lines()
        .enumerate()
        .filter(|(_, l)| !l.trim().is_empty())
        .map(|(i, l)| {
            serde_json::from_str(l)
                .map_err(|e| Error::refused(format!("{} line {}: {e}", what.display(), i + 1)))
        })
        .collect()
}

#[cfg(test)]
mod tests {
    use super::*;

    fn env(dir: &Path) {
        let p = env_path(dir, "c1", "e1");
        fs::create_dir_all(p.parent().unwrap()).unwrap();
        fs::write(p, "{}").unwrap();
    }

    fn rec<'a>(dir: &'a Path, kpi: &'a str, samples: Vec<f64>) -> Record<'a> {
        Record {
            results: dir,
            campaign: "c1",
            lane: "owner",
            arm: "rune-mac",
            kpi,
            unit: Some("ms"),
            samples,
            value: None,
            env: "e1",
            status: None,
            reason: None,
            rejected: false,
            warmup: false,
            gate_failed: None,
        }
    }

    #[test]
    fn run_value_follows_the_kpi_rule() {
        let d = tempfile::tempdir().unwrap();
        env(d.path());
        let p = record(&rec(d.path(), "key-to-screen", vec![10.0, 20.0, 30.0])).unwrap();
        let q = record(&rec(d.path(), "scroll-p95", vec![10.0, 20.0, 30.0])).unwrap();
        let a: RunLine = serde_json::from_str(fs::read_to_string(p).unwrap().trim()).unwrap();
        let b: RunLine = serde_json::from_str(fs::read_to_string(q).unwrap().trim()).unwrap();
        assert_eq!((a.value, a.n), (Some(20.0), 3));
        assert_eq!(b.value, Some(29.0));
    }

    #[test]
    fn appends_one_line_per_run() {
        let d = tempfile::tempdir().unwrap();
        env(d.path());
        let p = record(&rec(d.path(), "loc", vec![100.0])).unwrap();
        record(&rec(d.path(), "loc", vec![102.0])).unwrap();
        assert_eq!(fs::read_to_string(p).unwrap().lines().count(), 2);
    }

    #[test]
    fn refuses_bad_input() {
        let d = tempfile::tempdir().unwrap();
        env(d.path());
        assert!(record(&rec(d.path(), "nope", vec![1.0])).is_err());
        assert!(record(&rec(d.path(), "loc", vec![])).is_err());
        let mut r = rec(d.path(), "loc", vec![1.0]);
        r.env = "missing";
        assert!(record(&r).is_err());
        let mut r = rec(d.path(), "loc", vec![1.0]);
        r.lane = "lap";
        assert!(record(&r).is_err());
        let mut r = rec(d.path(), "loc", vec![1.0]);
        r.arm = "../x";
        assert!(record(&r).is_err());
        let mut r = rec(d.path(), "loc", vec![1.0]);
        r.value = Some(f64::NAN);
        assert!(record(&r).is_err());
        r.value = Some(f64::INFINITY);
        assert!(record(&r).is_err());
        let mut r = rec(d.path(), "loc", vec![]);
        r.status = Some("not run");
        assert!(record(&r).is_err(), "a status needs a reason");
        r.reason = Some("session gate");
        r.unit = None;
        assert!(record(&r).is_ok());
    }

    #[test]
    fn only_a_snapshot_keeps_a_run_with_failed_gates() {
        let d = tempfile::tempdir().unwrap();
        for campaign in ["campaign-1", "rehearsal"] {
            let p = env_path(d.path(), campaign, "e1");
            fs::create_dir_all(p.parent().unwrap()).unwrap();
            fs::write(p, "{}").unwrap();
        }
        let mut r = rec(d.path(), "loc", vec![1.0]);
        r.gate_failed = Some("load");
        r.campaign = "campaign-1";
        assert!(record(&r).is_err());
        r.campaign = "rehearsal";
        let line: RunLine =
            serde_json::from_str(fs::read_to_string(record(&r).unwrap()).unwrap().trim()).unwrap();
        assert_eq!(line.gate_failed.as_deref(), Some("load"));
        assert!(official("campaign-12") && !official("campaign-") && !official("campaign-1b"));
    }

    #[test]
    fn reads_gzip_then_plain() {
        let d = tempfile::tempdir().unwrap();
        let base = d.path().join("x.jsonl");
        let mut gz = flate2::write::GzEncoder::new(
            fs::File::create(gz_of(&base)).unwrap(),
            flate2::Compression::default(),
        );
        gz.write_all(b"{\"a\":1}\n").unwrap();
        gz.finish().unwrap();
        assert_eq!(read_joined(&base).unwrap().as_deref(), Some("{\"a\":1}\n"));
        fs::write(&base, "{\"a\":2}\n").unwrap();
        assert_eq!(
            read_joined(&base).unwrap().as_deref(),
            Some("{\"a\":1}\n{\"a\":2}\n")
        );
        assert_eq!(read_joined(&d.path().join("none.jsonl")).unwrap(), None);
    }
}
