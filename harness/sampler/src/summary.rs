//! `make report-data`: `results/<campaign>/summary.json`, the only input of the Report (PROTOCOL.md section 7).
//!
//! Refuses (exit 1) a campaign whose env files differ in `core_sha`, `dataset_hash` or `rune_rev`, a run that names a missing
//! env, and a file it cannot read. Then per (lane, arm, kpi) one cell, and per (kpi, lane) a comparison of every pair of arms
//! on one platform whose cells are `ok`.
//!
//! Every arm of the arm files has a cell for every KPI of its lanes, so a KPI without a source is "pending" with the reason,
//! never absent. `hot-reload` comes from the arm file, `voiceover` from the walker's verdicts and the owner's items,
//! `blind-rating` from the rating and its key (crate::sources). A runtime cell carries its median over its hello twin's;
//! a twin is in no comparison.
//!
//! A cell is, in order: the strongest explicit status of its file (blocked, not comparable, not run, pending); else
//! "not comparable" when a control that guards its KPI failed for the arm and lane; else "pending" when that control was
//! never recorded or fewer runs than the protocol's repeats exist; else "ok". Statistics always cover the runs there are:
//! rejected runs and warm-ups are skipped, and the rejected ones are counted.

use crate::compare;
use crate::control::ControlKind;
use crate::error::{Error, Result};
use crate::kpi::{self, Kpi};
use crate::results::{self, CONTROLS, ControlLine, RunLine};
use crate::sources::{self, Agreement, Arm, Arms, Rating, Verdicts};
use crate::stats::{self, Stats};
use serde::Serialize;
use serde_json::{Value, json};
use std::collections::{BTreeMap, BTreeSet};
use std::path::{Path, PathBuf};

/// The env fields that must be equal across a campaign (PROTOCOL.md section 3, one core, one dataset, pinned stacks).
pub const SHARED_FIELDS: [&str; 3] = ["core_sha", "dataset_hash", "rune_rev"];

/// One cell of the summary.
#[derive(Clone, Debug, PartialEq, Serialize)]
pub struct Cell {
    /// Lane.
    pub lane: String,
    /// Arm id.
    pub arm: String,
    /// KPI id.
    pub kpi: String,
    /// ok, not run, not comparable, pending or blocked.
    pub status: String,
    /// Unit of the values.
    pub unit: Option<String>,
    /// Median over runs.
    pub median: Option<f64>,
    /// IQR over runs.
    pub iqr: Option<f64>,
    /// p95 over runs.
    pub p95: Option<f64>,
    /// Lower end of the bootstrap 95 % interval of the median.
    pub ci_low: Option<f64>,
    /// Upper end.
    pub ci_high: Option<f64>,
    /// Runs counted.
    pub n: usize,
    /// Runs rejected by a gate.
    pub rejected: usize,
    /// Counted runs a snapshot kept although a gate failed.
    #[serde(skip_serializing_if = "is_zero")]
    pub gate_failed: usize,
    /// Why the cell is not ok; the reasons of rejected runs.
    pub reason: Option<String>,
    /// A runtime cell: the median minus its hello twin's median of the same lane, both "ok".
    pub over_twin: Option<f64>,
    /// The parts behind the value: change cost, hot reload, VoiceOver, blind rating.
    pub detail: Option<Value>,
}

fn is_zero(n: &usize) -> bool {
    *n == 0
}

/// One comparison of two arms.
#[derive(Clone, Debug, PartialEq, Serialize)]
pub struct Comparison {
    /// KPI id.
    pub kpi: String,
    /// Lane.
    pub lane: String,
    /// First arm.
    pub a: String,
    /// Second arm.
    pub b: String,
    /// Median of A.
    pub a_median: f64,
    /// Median of B.
    pub b_median: f64,
    /// Gap in percent of the larger median.
    pub gap_pct: f64,
    /// "A", "B" or "no call".
    pub call: String,
    /// "absolute", or "guard" for a runtime KPI of the agent lane: the Report does not rank on it.
    pub basis: String,
}

/// The file.
#[derive(Debug, Serialize)]
pub struct Summary {
    /// Campaign tag.
    pub campaign: String,
    /// True for a tag that is not `campaign-<n>`: not official (PROTOCOL.md section 3).
    pub snapshot: bool,
    /// The shared env fields.
    pub core_sha: Value,
    /// The shared dataset hash.
    pub dataset_hash: Value,
    /// The shared Rune rev.
    pub rune_rev: Value,
    /// Cells ordered by lane, arm, kpi.
    pub cells: Vec<Cell>,
    /// Comparisons ordered by kpi, lane, arms.
    pub comparisons: Vec<Comparison>,
    /// Per criterion, how often a repeated pair of the blind rating got the same answer.
    pub rating_agreement: BTreeMap<String, Agreement>,
}

/// The env files of a campaign by id.
pub fn read_envs(results_dir: &Path, campaign: &str) -> Result<BTreeMap<String, Value>> {
    let dir = results_dir.join(campaign).join("env");
    let mut ids = BTreeSet::new();
    if dir.is_dir() {
        for e in std::fs::read_dir(&dir)? {
            let name = e?.file_name().to_string_lossy().into_owned();
            if let Some(id) = name
                .strip_suffix(".json.gz")
                .or_else(|| name.strip_suffix(".json"))
            {
                ids.insert(id.to_string());
            }
        }
    }
    let mut envs = BTreeMap::new();
    for id in ids {
        let path = results::env_path(results_dir, campaign, &id);
        let text = results::read_joined(&path)?.unwrap_or_default();
        // A packed env written again since reads as two documents: the last one is current.
        let v = serde_json::Deserializer::from_str(&text)
            .into_iter::<Value>()
            .last()
            .ok_or_else(|| Error::refused(format!("{}: empty", path.display())))?
            .map_err(|e| Error::refused(format!("{}: {e}", path.display())))?;
        envs.insert(id, v);
    }
    Ok(envs)
}

/// The refusal text when the env files disagree on a shared field, else the shared values.
pub fn check_envs(campaign: &str, envs: &BTreeMap<String, Value>) -> Result<[Value; 3]> {
    if envs.is_empty() {
        return Err(Error::refused(format!(
            "campaign {campaign} has no env files in results/{campaign}/env"
        )));
    }
    let mut problems = Vec::new();
    let mut shared = [Value::Null, Value::Null, Value::Null];
    for (i, field) in SHARED_FIELDS.iter().enumerate() {
        let mut by_value: BTreeMap<String, Vec<&str>> = BTreeMap::new();
        for (id, env) in envs {
            match env.get(field) {
                None => problems.push(format!("{field} is missing in env {id}")),
                Some(v) => by_value.entry(v.to_string()).or_default().push(id),
            }
        }
        if by_value.len() > 1 {
            let parts: Vec<String> = by_value
                .iter()
                .map(|(v, ids)| format!("{v} in {}", ids.join(", ")))
                .collect();
            problems.push(format!("{field} differs: {}", parts.join("; ")));
        }
        if let Some((v, _)) = by_value.iter().next() {
            shared[i] = serde_json::from_str(v).unwrap_or(Value::Null);
        }
    }
    if problems.is_empty() {
        Ok(shared)
    } else {
        Err(Error::refused(format!(
            "campaign {campaign} mixes environments:\n  {}",
            problems.join("\n  ")
        )))
    }
}

#[derive(Clone, Copy, PartialEq, Eq)]
enum ControlState {
    Passed,
    Failed,
    Missing,
}

fn control_state(controls: &[ControlLine], kind: ControlKind) -> ControlState {
    match controls
        .iter()
        .rev()
        .find(|c| c.verdict.control == kind.id())
    {
        None => ControlState::Missing,
        Some(c) if c.verdict.pass => ControlState::Passed,
        Some(_) => ControlState::Failed,
    }
}

fn strength(status: &str) -> u8 {
    match status {
        "blocked" => 4,
        "not comparable" => 3,
        "not run" => 2,
        _ => 1,
    }
}

fn build_cell(
    lane: &str,
    arm: &str,
    k: &Kpi,
    lines: &[RunLine],
    controls: &[ControlLine],
) -> (Cell, Option<Stats>) {
    let rejected: Vec<&RunLine> = lines.iter().filter(|l| l.rejected).collect();
    let marks: Vec<&RunLine> = lines
        .iter()
        .filter(|l| !l.rejected && l.status.as_deref().is_some_and(|s| s != "ok"))
        .collect();
    let runs: Vec<&RunLine> = lines
        .iter()
        .filter(|l| {
            !l.rejected
                && !l.warmup
                && l.status.as_deref().is_none_or(|s| s == "ok")
                && l.value.is_some()
        })
        .collect();
    let values: Vec<f64> = runs.iter().filter_map(|l| l.value).collect();
    let st = stats::describe(&values);
    let unit = runs
        .iter()
        .map(|l| l.unit.clone())
        .find(|u| !u.is_empty())
        .or_else(|| lines.iter().map(|l| l.unit.clone()).find(|u| !u.is_empty()));

    let ctrl = k.control.map(|c| (c, control_state(controls, c)));
    let (status, reason) = if let Some(m) = marks
        .iter()
        .max_by_key(|m| strength(m.status.as_deref().unwrap_or("")))
    {
        (m.status.clone().unwrap_or_default(), m.reason.clone())
    } else if runs.is_empty() {
        ("pending".to_string(), Some("no run recorded".to_string()))
    } else if let Some((c, ControlState::Failed)) = ctrl {
        (
            "not comparable".to_string(),
            Some(format!("control {} failed", c.id())),
        )
    } else if let Some((c, ControlState::Missing)) = ctrl {
        (
            "pending".to_string(),
            Some(format!("control {} not recorded", c.id())),
        )
    } else if runs.len() < k.min_runs {
        (
            "pending".to_string(),
            Some(format!("{} of {} runs", runs.len(), k.min_runs)),
        )
    } else {
        ("ok".to_string(), None)
    };
    let reason = reason.or_else(|| {
        let rs: Vec<String> = rejected.iter().filter_map(|l| l.reason.clone()).collect();
        (!rs.is_empty()).then(|| format!("rejected: {}", rs.join("; ")))
    });
    let cell = Cell {
        lane: lane.into(),
        arm: arm.into(),
        kpi: k.id.into(),
        status,
        unit,
        median: st.map(|s| s.median),
        iqr: st.map(|s| s.iqr),
        p95: st.map(|s| s.p95),
        ci_low: st.map(|s| s.ci_low),
        ci_high: st.map(|s| s.ci_high),
        n: runs.len(),
        rejected: rejected.len(),
        gate_failed: runs.iter().filter(|l| l.gate_failed.is_some()).count(),
        reason,
        over_twin: None,
        detail: change_detail(k, &runs),
    };
    (cell, st)
}

/// `scripts/kpi-change.sh` records the samples [files, lines, minutes], the value being the lines.
fn change_detail(k: &Kpi, runs: &[&RunLine]) -> Option<Value> {
    match runs.last() {
        Some(l) if k.id == "change-cost" => match l.samples[..] {
            [files, lines, minutes] => {
                Some(json!({"files": files, "lines": lines, "minutes": minutes}))
            }
            _ => None,
        },
        _ => None,
    }
}

/// A cell that no run file made: "ok" without a reason, else "pending" with it.
fn sourced_cell(
    lane: &str,
    arm: &str,
    kpi: &str,
    unit: Option<&str>,
    value: Option<f64>,
    pending: Option<String>,
    detail: Option<Value>,
) -> (Cell, Option<Stats>) {
    let st = value.and_then(|v| stats::describe(&[v]));
    let cell = Cell {
        lane: lane.into(),
        arm: arm.into(),
        kpi: kpi.into(),
        status: if pending.is_some() { "pending" } else { "ok" }.into(),
        unit: unit.map(str::to_string),
        median: st.map(|s| s.median),
        iqr: st.map(|s| s.iqr),
        p95: st.map(|s| s.p95),
        ci_low: st.map(|s| s.ci_low),
        ci_high: st.map(|s| s.ci_high),
        n: usize::from(st.is_some()),
        rejected: 0,
        gate_failed: 0,
        reason: pending,
        over_twin: None,
        detail,
    };
    (cell, st)
}

/// The VoiceOver cell of a walked arm: the items that pass of both halves, "pending" until all 20 are judged.
fn voiceover_cell(
    lane: &str,
    arm: &str,
    auto: Option<Verdicts>,
    manual: Option<Verdicts>,
) -> (Cell, Option<Stats>) {
    let mut missing = Vec::new();
    for (name, half, all) in [
        ("automatic", auto, sources::AUTOMATIC_ITEMS),
        ("manual", manual, sources::MANUAL_ITEMS),
    ] {
        let judged = half.map_or(0, Verdicts::judged);
        if judged != all {
            missing.push(format!("{judged} of {all} {name} items judged"));
        }
    }
    let pass = auto.map_or(0, |v| v.pass) + manual.map_or(0, |v| v.pass);
    let pass =
        (auto.is_some() || manual.is_some()).then(|| f64::from(u32::try_from(pass).unwrap_or(0)));
    sourced_cell(
        lane,
        arm,
        "voiceover",
        Some("items"),
        pass,
        (!missing.is_empty()).then(|| missing.join("; ")),
        Some(json!({"automatic": auto, "manual": manual})),
    )
}

/// The hot-reload cell of an arm file: seconds measured by hand, or "none" where the stack has no reload.
fn hot_reload_cell(id: &str, arm: &Arm) -> Result<(Cell, Option<Stats>)> {
    let cell = |value, pending: Option<&str>, detail| {
        sourced_cell(
            "agent",
            id,
            "hot-reload",
            Some("s"),
            value,
            pending.map(str::to_string),
            detail,
        )
    };
    Ok(match arm.hot_reload.as_deref() {
        None => cell(None, Some("the arm file has no hot_reload key"), None),
        Some("none") => {
            let mut c = cell(None, None, Some(json!({"hot_reload": "none"})));
            c.0.reason = Some("none: the arm's stack has no hot reload".into());
            c
        }
        Some(s) => {
            let seconds = s.parse::<f64>().ok().filter(|v| v.is_finite() && *v > 0.0);
            let seconds = seconds.ok_or_else(|| {
                Error::refused(format!(
                    "arm {id}: hot_reload is \"none\" or seconds, not {s}"
                ))
            })?;
            cell(Some(seconds), None, None)
        }
    })
}

/// The lanes in which an arm must show a KPI (PROTOCOL.md section 1). A hello twin is a floor: runtime KPIs, size,
/// build time and LOC, no judgement of its own.
fn lanes_of(k: &Kpi, arm: &Arm) -> &'static [&'static str] {
    let ios = arm.platform == "ios";
    let floor = k.runtime
        || matches!(
            k.id,
            "bundle-size" | "build-clean" | "build-incremental" | "loc"
        );
    if arm.hello_of.is_some() && !floor {
        return &[];
    }
    match k.id {
        _ if k.runtime && ios => &["phone"],
        _ if k.runtime => &["agent", "owner"],
        "voiceover" if ios => &["phone"],
        "voiceover" | "blind-rating" => &["owner"],
        _ => &["agent"],
    }
}

/// Add the cells no run file made: hot reload, the blind rating, and a "pending" cell for everything else that is missing.
fn complete(
    cells: &mut Vec<(Cell, Option<Stats>)>,
    arms: &Arms,
    manual: &BTreeMap<String, Verdicts>,
    rating: Option<&Rating>,
) -> Result<()> {
    let mut have: BTreeSet<(String, String, String)> = cells
        .iter()
        .map(|(c, _)| (c.lane.clone(), c.arm.clone(), c.kpi.clone()))
        .collect();
    let mut add = |cells: &mut Vec<(Cell, Option<Stats>)>, cell: (Cell, Option<Stats>)| {
        let key = (cell.0.lane.clone(), cell.0.arm.clone(), cell.0.kpi.clone());
        if have.insert(key) {
            cells.push(cell);
        }
    };
    for (id, arm) in arms {
        for k in &kpi::KPIS {
            for lane in lanes_of(k, arm) {
                let cell = match k.id {
                    "hot-reload" => hot_reload_cell(id, arm)?,
                    // Not walked here: the owner's items still show.
                    "voiceover" => voiceover_cell(lane, id, None, manual.get(id).copied()),
                    "blind-rating" => {
                        let detail = rating.and_then(|r| r.detail(id));
                        let why = detail.is_none().then(|| {
                            "no rating of this arm in rating/ratings.json with its key".to_string()
                        });
                        sourced_cell(lane, id, k.id, None, None, why, detail)
                    }
                    _ => build_cell(lane, id, k, &[], &[]),
                };
                add(cells, cell);
            }
        }
    }
    Ok(())
}

fn is_twin(arm: &str, arms: &Arms) -> bool {
    arm.ends_with("-hello") || arms.get(arm).is_some_and(|a| a.hello_of.is_some())
}

/// Set `over_twin` of every "ok" runtime cell whose arm has a twin with an "ok" cell of the same lane and KPI.
fn over_twins(cells: &mut [(Cell, Option<Stats>)], arms: &Arms) {
    let mut floors: BTreeMap<(String, String, String), f64> = BTreeMap::new();
    for (c, _) in cells.iter() {
        let of = arms.get(&c.arm).and_then(|a| a.hello_of.clone());
        if let (Some(of), Some(median), "ok") = (of, c.median, c.status.as_str()) {
            floors.insert((c.lane.clone(), of, c.kpi.clone()), median);
        }
    }
    for (c, _) in cells.iter_mut() {
        if c.status != "ok" || !kpi::find(&c.kpi).is_some_and(|k| k.runtime) {
            continue;
        }
        let floor = floors.get(&(c.lane.clone(), c.arm.clone(), c.kpi.clone()));
        c.over_twin = match (c.median, floor) {
            (Some(m), Some(f)) => Some(((m - f) * 1000.0).round() / 1000.0),
            _ => None,
        };
    }
}

fn platform(arm: &str) -> &'static str {
    if arm.contains("ios") { "ios" } else { "mac" }
}

fn comparisons(cells: &[(Cell, Option<Stats>)], arms: &Arms) -> Vec<Comparison> {
    let mut out = Vec::new();
    for (i, (a, sa)) in cells.iter().enumerate() {
        for (b, sb) in &cells[i + 1..] {
            let (Some(sa), Some(sb)) = (sa, sb) else {
                continue;
            };
            let Some(k) = kpi::find(&a.kpi) else { continue };
            if a.kpi != b.kpi
                || a.lane != b.lane
                || a.status != "ok"
                || b.status != "ok"
                || platform(&a.arm) != platform(&b.arm)
                || is_twin(&a.arm, arms)
                || is_twin(&b.arm, arms)
            {
                continue;
            }
            let d = compare::decide(sa, sb, k.higher_is_better);
            out.push(Comparison {
                kpi: a.kpi.clone(),
                lane: a.lane.clone(),
                a: a.arm.clone(),
                b: b.arm.clone(),
                a_median: sa.median,
                b_median: sb.median,
                gap_pct: (d.gap_pct * 100.0).round() / 100.0,
                call: d.call.to_string(),
                basis: if a.lane == "agent" && k.runtime {
                    "guard"
                } else {
                    "absolute"
                }
                .to_string(),
            });
        }
    }
    out.sort_by(|x, y| (&x.kpi, &x.lane, &x.a, &x.b).cmp(&(&y.kpi, &y.lane, &y.a, &y.b)));
    out
}

/// Build the summary of a campaign.
pub fn build(results_dir: &Path, campaign: &str) -> Result<Summary> {
    let root = results_dir.join(campaign);
    if !root.is_dir() {
        return Err(Error::usage(format!(
            "{} is not a directory",
            root.display()
        )));
    }
    let envs = read_envs(results_dir, campaign)?;
    let [core_sha, dataset_hash, rune_rev] = check_envs(campaign, &envs)?;

    let arms = sources::read_arms(&sources::arms_dir(results_dir))?;
    let manual = sources::manual_voiceover(&root)?;
    let rating = sources::blind_rating(&root)?;

    let mut cells: Vec<(Cell, Option<Stats>)> = Vec::new();
    for lane in sources::lanes(&root)? {
        // The walker's verdicts make a cell even where no run line was recorded.
        for arm in arms.keys() {
            let dir = root.join(&lane).join(arm);
            if !dir.join("voiceover.jsonl").exists()
                && !dir.join("voiceover.jsonl.gz").exists()
                && let Some(auto) = sources::a11y_file(&root, &lane, arm)?
            {
                cells.push(voiceover_cell(
                    &lane,
                    arm,
                    Some(auto),
                    manual.get(arm).copied(),
                ));
            }
        }
        for arm in results::subdirs(&root.join(&lane))?
            .into_iter()
            .filter(|a| a != "a11y")
        {
            let dir = root.join(&lane).join(&arm);
            let control_text = results::read_joined(&dir.join(format!("{CONTROLS}.jsonl")))?;
            let controls: Vec<ControlLine> = match control_text {
                Some(t) => results::parse_lines(&t, &dir.join(CONTROLS))?,
                None => Vec::new(),
            };
            for c in &controls {
                if !envs.contains_key(&c.env) {
                    return Err(Error::refused(format!(
                        "{}/{CONTROLS}: env \"{}\" has no file in results/{campaign}/env",
                        dir.display(),
                        c.env
                    )));
                }
            }
            for stem in results::stems(&dir)?.into_iter().filter(|s| s != CONTROLS) {
                let k = kpi::find(&stem).ok_or_else(|| {
                    Error::refused(format!("{}: {stem} is not a KPI id", dir.display()))
                })?;
                let path = dir.join(format!("{stem}.jsonl"));
                let lines: Vec<RunLine> =
                    results::parse_lines(&results::read_joined(&path)?.unwrap_or_default(), &path)?;
                for l in &lines {
                    if !envs.contains_key(&l.env) {
                        return Err(Error::refused(format!(
                            "{}: env \"{}\" has no file in results/{campaign}/env",
                            path.display(),
                            l.env
                        )));
                    }
                }
                let mut cell = build_cell(&lane, &arm, k, &lines, &controls);
                // An explicit mark stands; else the walk's verdicts (its file, or the recorded samples) and the owner's items.
                let marked = lines
                    .iter()
                    .any(|l| !l.rejected && l.status.as_deref().is_some_and(|s| s != "ok"));
                if k.id == "voiceover" && !marked {
                    let recorded = lines
                        .iter()
                        .rev()
                        .find(|l| !l.rejected && l.value.is_some());
                    let auto = sources::a11y_file(&root, &lane, &arm)?
                        .or_else(|| recorded.map(|l| Verdicts::from_samples(&l.samples)));
                    if auto.is_some() {
                        cell = voiceover_cell(&lane, &arm, auto, manual.get(&arm).copied());
                    }
                }
                cells.push(cell);
            }
        }
    }
    complete(&mut cells, &arms, &manual, rating.as_ref())?;
    over_twins(&mut cells, &arms);
    cells.sort_by(|x, y| (&x.0.lane, &x.0.arm, &x.0.kpi).cmp(&(&y.0.lane, &y.0.arm, &y.0.kpi)));
    let comparisons = comparisons(&cells, &arms);
    Ok(Summary {
        campaign: campaign.into(),
        snapshot: !results::official(campaign),
        core_sha,
        dataset_hash,
        rune_rev,
        cells: cells.into_iter().map(|c| c.0).collect(),
        comparisons,
        rating_agreement: rating.map(|r| r.agreement).unwrap_or_default(),
    })
}

/// Build and write `results/<campaign>/summary.json`; returns its path.
pub fn write(results_dir: &Path, campaign: &str) -> Result<PathBuf> {
    let summary = build(results_dir, campaign)?;
    let path = results_dir.join(campaign).join("summary.json");
    std::fs::write(&path, serde_json::to_string_pretty(&summary)? + "\n")?;
    Ok(path)
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::control;
    use serde_json::json;

    fn line(kpi: &str, value: f64) -> RunLine {
        RunLine {
            gate_baseline_cpu: None,
            gate_baseline_n: None,
            campaign: "c".into(),
            lane: "owner".into(),
            arm: "a".into(),
            kpi: kpi.into(),
            value: Some(value),
            unit: "MiB".into(),
            n: 1,
            samples: vec![value],
            env: "e".into(),
            status: None,
            reason: None,
            rejected: false,
            warmup: false,
            gate_failed: None,
        }
    }

    fn ctl(v: control::Verdict) -> ControlLine {
        ControlLine {
            verdict: v,
            env: "e".into(),
        }
    }

    fn cell(kpi: &str, lines: &[RunLine], controls: &[ControlLine]) -> Cell {
        build_cell("owner", "a", kpi::find(kpi).unwrap(), lines, controls).0
    }

    #[test]
    fn five_runs_with_a_passed_control_is_ok() {
        let lines: Vec<_> = [500.0, 505.0, 510.0, 498.0, 502.0]
            .iter()
            .map(|v| line("mem-10k", *v))
            .collect();
        let c = cell("mem-10k", &lines, &[ctl(control::ballast(100.0, 301.0))]);
        assert_eq!((c.status.as_str(), c.n, c.median), ("ok", 5, Some(502.0)));
    }

    #[test]
    fn failed_control_is_not_comparable_and_missing_is_pending() {
        let lines: Vec<_> = (0..5)
            .map(|i| line("mem-10k", 500.0 + f64::from(i)))
            .collect();
        let c = cell("mem-10k", &lines, &[ctl(control::ballast(100.0, 150.0))]);
        assert_eq!(c.status, "not comparable");
        assert_eq!(c.reason.as_deref(), Some("control ballast failed"));
        assert_eq!(cell("mem-10k", &lines, &[]).status, "pending");
        // The latest verdict wins: a rerun that passes clears the mark.
        let both = [
            ctl(control::ballast(100.0, 150.0)),
            ctl(control::ballast(100.0, 300.0)),
        ];
        assert_eq!(cell("mem-10k", &lines, &both).status, "ok");
    }

    #[test]
    fn too_few_runs_is_pending_but_has_stats() {
        let lines: Vec<_> = (0..3)
            .map(|i| line("cold-start", 100.0 + f64::from(i)))
            .collect();
        let c = cell("cold-start", &lines, &[]);
        assert_eq!(
            (c.status.as_str(), c.n, c.reason.as_deref()),
            ("pending", 3, Some("3 of 18 runs"))
        );
        assert_eq!(c.median, Some(101.0));
    }

    #[test]
    fn rejected_and_warmup_runs_are_skipped_and_counted() {
        let mut lines: Vec<_> = (0..5)
            .map(|i| line("idle-cpu", 1.0 + f64::from(i)))
            .collect();
        let mut bad = line("idle-cpu", 99.0);
        bad.rejected = true;
        bad.value = None;
        bad.reason = Some("gate load".into());
        let mut warm = line("idle-cpu", 77.0);
        warm.warmup = true;
        lines.extend([bad, warm]);
        let c = cell("idle-cpu", &lines, &[]);
        assert_eq!(
            (c.status.as_str(), c.n, c.rejected, c.median),
            ("ok", 5, 1, Some(3.0))
        );
        assert_eq!(c.reason.as_deref(), Some("rejected: gate load"));
    }

    #[test]
    fn explicit_marks_win_and_the_strongest_is_taken() {
        let mut a = line("scroll-p95", 1.0);
        a.value = None;
        a.status = Some("not run".into());
        a.reason = Some("session gate".into());
        let mut b = a.clone();
        b.status = Some("blocked".into());
        b.reason = Some("upstream".into());
        let c = cell("scroll-p95", &[a.clone()], &[]);
        assert_eq!(
            (c.status.as_str(), c.reason.as_deref(), c.n),
            ("not run", Some("session gate"), 0)
        );
        assert_eq!(cell("scroll-p95", &[a, b], &[]).status, "blocked");
    }

    fn envs(core_a: &str, core_b: &str) -> BTreeMap<String, Value> {
        BTreeMap::from([
            (
                "a".to_string(),
                json!({"core_sha": core_a, "dataset_hash": "d", "rune_rev": null}),
            ),
            (
                "b".to_string(),
                json!({"core_sha": core_b, "dataset_hash": "d", "rune_rev": null}),
            ),
        ])
    }

    #[test]
    fn mixed_core_sha_is_named() {
        let e = check_envs("c", &envs("1", "2")).unwrap_err();
        assert_eq!(e.code, 1);
        assert!(
            e.msg.contains("core_sha differs") && !e.msg.contains("dataset_hash"),
            "{}",
            e.msg
        );
        assert!(check_envs("c", &envs("1", "1")).is_ok());
    }

    #[test]
    fn dataset_and_rune_differences_and_missing_fields_are_named() {
        let mut e = envs("1", "1");
        e.insert(
            "b".into(),
            json!({"core_sha": "1", "dataset_hash": "x", "rune_rev": "r"}),
        );
        let m = check_envs("c", &e).unwrap_err().msg;
        assert!(
            m.contains("dataset_hash differs") && m.contains("rune_rev differs"),
            "{m}"
        );
        e.insert("b".into(), json!({"dataset_hash": "d", "rune_rev": null}));
        assert!(
            check_envs("c", &e)
                .unwrap_err()
                .msg
                .contains("core_sha is missing in env b")
        );
        assert!(check_envs("c", &BTreeMap::new()).is_err());
    }

    fn okcell(
        arm: &str,
        kpi: &str,
        lane: &str,
        median: f64,
        lo: f64,
        hi: f64,
    ) -> (Cell, Option<Stats>) {
        let st = Stats {
            n: 5,
            median,
            iqr: 1.0,
            p95: hi,
            ci_low: lo,
            ci_high: hi,
        };
        let c = Cell {
            lane: lane.into(),
            arm: arm.into(),
            kpi: kpi.into(),
            status: "ok".into(),
            unit: None,
            median: Some(median),
            iqr: None,
            p95: None,
            ci_low: None,
            ci_high: None,
            n: 5,
            rejected: 0,
            gate_failed: 0,
            reason: None,
            over_twin: None,
            detail: None,
        };
        (c, Some(st))
    }

    #[test]
    fn comparisons_stay_on_one_platform_lane_and_ok_cells() {
        let mut off = okcell("tauri-wry", "loc", "agent", 10.0, 9.0, 11.0);
        off.0.status = "pending".into();
        let cells = vec![
            okcell("rune-mac", "loc", "agent", 100.0, 99.0, 101.0),
            okcell("swift-mac", "loc", "agent", 80.0, 79.0, 81.0),
            okcell("swift-ios", "loc", "agent", 10.0, 9.0, 11.0),
            okcell("swift-mac", "loc", "owner", 10.0, 9.0, 11.0),
            off,
        ];
        let cmp = comparisons(&cells, &Arms::new());
        assert_eq!(cmp.len(), 1);
        assert_eq!(
            (
                cmp[0].a.as_str(),
                cmp[0].b.as_str(),
                cmp[0].call.as_str(),
                cmp[0].gap_pct
            ),
            ("rune-mac", "swift-mac", "B", 20.0)
        );
        assert_eq!(cmp[0].basis, "absolute");
    }

    #[test]
    fn agent_runtime_comparisons_are_guards() {
        let cells = vec![
            okcell("rune-mac", "mem-10k", "agent", 100.0, 99.0, 101.0),
            okcell("swift-mac", "mem-10k", "agent", 50.0, 49.0, 51.0),
        ];
        assert_eq!(comparisons(&cells, &Arms::new())[0].basis, "guard");
    }
}
