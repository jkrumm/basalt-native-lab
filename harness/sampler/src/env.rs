//! `sampler env`: the env.json of PROTOCOL.md section 3 (git sha, core sha, dataset hash, Rune rev, toolchain versions,
//! hw.model, display mode and refresh rate, scale factor, power source, thermal state, load average, uptime).
//!
//! The core sha is the last commit that touched `core/`: every arm of a campaign links the core of one checkout, and two
//! checkouts with the same core tree history share it. A device lane overrides the host fields it replaces with `--set`.

use crate::error::{Error, Result};
use crate::gates::BaselineLoad;
use crate::parse;
use serde_json::{Map, Value, json};
use sha2::{Digest, Sha256};
use std::path::Path;
use std::process::Command;
use std::time::{SystemTime, UNIX_EPOCH};

/// Run a program and return its trimmed stdout, or `None` when it is missing or fails.
fn cmd(program: &str, args: &[&str], cwd: Option<&Path>) -> Option<String> {
    let mut c = Command::new(program);
    c.args(args);
    if let Some(d) = cwd {
        c.current_dir(d);
    }
    let out = c.output().ok()?;
    out.status
        .success()
        .then(|| String::from_utf8_lossy(&out.stdout).trim().to_string())
}

fn first_line(s: Option<String>) -> Value {
    s.and_then(|s| s.lines().next().map(str::to_string))
        .map_or(Value::Null, Value::String)
}

/// Lower-case hex sha256 of a file.
pub fn sha256_file(path: &Path) -> Result<String> {
    let bytes =
        std::fs::read(path).map_err(|e| Error::usage(format!("{}: {e}", path.display())))?;
    Ok(Sha256::digest(&bytes)
        .iter()
        .map(|b| format!("{b:02x}"))
        .collect())
}

/// The first `rev = "<sha>"` of a Cargo.toml text: the Rune pin.
pub fn rune_rev(cargo_toml: &str) -> Option<String> {
    let rest = cargo_toml.split("rev = \"").nth(1)?;
    let rev = rest.split('"').next()?;
    (!rev.is_empty()).then(|| rev.to_string())
}

/// `stamp.json` of a run root that is no checkout (the owner kit): the shas of the commit it was built from.
#[derive(Debug, PartialEq, serde::Deserialize)]
pub struct Stamp {
    /// The commit the kit was built from.
    pub git_sha: String,
    /// The last commit that touched `core/` there.
    pub core_sha: String,
}

fn read_stamp(repo: &Path) -> Result<Option<Stamp>> {
    let path = repo.join("stamp.json");
    match std::fs::read_to_string(&path) {
        Ok(text) => {
            Ok(Some(serde_json::from_str(&text).map_err(|e| {
                Error::usage(format!("{}: {e}", path.display()))
            })?))
        }
        Err(e) if e.kind() == std::io::ErrorKind::NotFound => Ok(None),
        Err(e) => Err(Error::usage(format!("{}: {e}", path.display()))),
    }
}

/// The fields of the host and the checkout.
pub struct Opts<'a> {
    /// The repo root.
    pub repo: &'a Path,
    /// The core sha when the arm reports its own; else the last commit touching `core/`.
    pub core_sha: Option<String>,
    /// Replacements of top-level keys (`--set key=json-or-text`).
    pub set: Vec<(String, Value)>,
}

/// Parse `key=value`: the value is JSON when it parses, else text.
pub fn parse_set(s: &str) -> Result<(String, Value)> {
    let (k, v) = s
        .split_once('=')
        .ok_or_else(|| Error::usage(format!("--set {s}: expected key=value")))?;
    let value = serde_json::from_str(v).unwrap_or_else(|_| Value::String(v.to_string()));
    Ok((k.to_string(), value))
}

/// Put the baseline load of one gate check into a run's env file; a check that never sampled the load clears it.
pub fn set_gate_baseline(path: &Path, load: Option<BaselineLoad>) -> Result<()> {
    let text = std::fs::read_to_string(path)
        .map_err(|e| Error::usage(format!("{}: {e}", path.display())))?;
    let mut map: Map<String, Value> = serde_json::from_str(&text)?;
    map.remove("gate_baseline_cpu");
    map.remove("gate_baseline_n");
    if let Some((cpu, n)) = load {
        map.insert("gate_baseline_cpu".into(), json!(cpu));
        map.insert("gate_baseline_n".into(), json!(n));
    }
    std::fs::write(path, serde_json::to_string_pretty(&map)? + "\n")?;
    Ok(())
}

/// Collect env.json's fields.
pub fn collect(o: &Opts) -> Result<Map<String, Value>> {
    let repo = Some(o.repo);
    let stamp = read_stamp(o.repo)?;
    let git_sha = match &stamp {
        Some(s) => s.git_sha.clone(),
        None => cmd("git", &["rev-parse", "HEAD"], repo)
            .ok_or_else(|| Error::usage(format!("{} is not a git checkout", o.repo.display())))?,
    };
    let dirty = stamp.is_none()
        && cmd(
            "git",
            &["status", "--porcelain", "--untracked-files=no"],
            repo,
        )
        .is_some_and(|s| !s.is_empty());
    let core_sha = match (&o.core_sha, &stamp) {
        (Some(s), _) => s.clone(),
        (None, Some(s)) => s.core_sha.clone(),
        (None, None) => cmd("git", &["log", "-1", "--format=%H", "--", "core"], repo)
            .filter(|s| !s.is_empty())
            .ok_or_else(|| Error::usage("no commit touches core/; pass --core-sha"))?,
    };
    let dataset_hash = sha256_file(&o.repo.join("dataset/manifest.json"))?;
    let rune = std::fs::read_to_string(o.repo.join("arms/rune/Cargo.toml"))
        .ok()
        .and_then(|t| rune_rev(&t));

    let batt = cmd("pmset", &["-g", "batt"], None).unwrap_or_default();
    let pm = cmd("pmset", &["-g"], None).unwrap_or_default();
    let therm = cmd("pmset", &["-g", "therm"], None).unwrap_or_default();
    let display = cmd("system_profiler", &["SPDisplaysDataType", "-json"], None)
        .and_then(|j| parse::display(&j));
    let now = SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map_or(0, |d| d.as_secs());
    let boot = cmd("sysctl", &["-n", "kern.boottime"], None).and_then(|s| parse::boot_sec(&s));

    let mut m = Map::new();
    m.insert("schema".into(), json!("basalt-lab-env/1"));
    m.insert("captured_at_unix".into(), json!(now));
    m.insert("git_sha".into(), json!(git_sha));
    m.insert("git_dirty".into(), json!(dirty));
    m.insert("core_sha".into(), json!(core_sha));
    m.insert("dataset_hash".into(), json!(dataset_hash));
    m.insert("rune_rev".into(), rune.map_or(Value::Null, Value::String));
    m.insert(
        "toolchain".into(),
        json!({
            "rustc": first_line(cmd("rustc", &["--version"], repo)),
            "cargo": first_line(cmd("cargo", &["--version"], repo)),
            "swift": first_line(cmd("swift", &["--version"], None)),
            "xcode": cmd("xcodebuild", &["-version"], None).map_or(Value::Null, |s| Value::String(s.lines().collect::<Vec<_>>().join(", "))),
            "bun": first_line(cmd("bun", &["--version"], None)),
        }),
    );
    m.insert(
        "macos".into(),
        first_line(cmd("sw_vers", &["-productVersion"], None)),
    );
    m.insert(
        "hw_model".into(),
        first_line(cmd("sysctl", &["-n", "hw.model"], None)),
    );
    m.insert(
        "display".into(),
        display.map_or(
            Value::Null,
            |d| json!({ "mode": d.mode, "refresh_hz": d.refresh_hz, "scale": d.scale }),
        ),
    );
    m.insert(
        "power_source".into(),
        json!(parse::power_source(&batt).id()),
    );
    m.insert(
        "low_power_mode".into(),
        parse::low_power_mode(&pm).map_or(Value::Null, Value::Bool),
    );
    m.insert(
        "thermal_state".into(),
        json!(if parse::thermal_warning(&therm).is_some() {
            "warning"
        } else {
            "nominal"
        }),
    );
    m.insert(
        "load_avg".into(),
        cmd("sysctl", &["-n", "vm.loadavg"], None)
            .and_then(|s| parse::load_avg(&s))
            .map_or(
                Value::Null,
                |l| json!({ "m1": l[0], "m5": l[1], "m15": l[2] }),
            ),
    );
    m.insert(
        "uptime_s".into(),
        boot.map_or(Value::Null, |b| json!(now.saturating_sub(b))),
    );
    for (k, v) in &o.set {
        m.insert(k.clone(), v.clone());
    }
    Ok(m)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn rune_rev_is_the_first_pin() {
        let t = "[workspace.dependencies]\nrune = { git = \"https://example.com/rune\", rev = \"ff611433\" }\nother = { rev = \"abc\" }\n";
        assert_eq!(rune_rev(t).as_deref(), Some("ff611433"));
        assert_eq!(rune_rev("[package]\nname = \"x\"\n"), None);
    }

    #[test]
    fn a_stamp_stands_in_for_the_checkout() {
        let dir = std::env::temp_dir().join(format!("sampler-stamp-{}", std::process::id()));
        std::fs::create_dir_all(&dir).unwrap();
        assert_eq!(read_stamp(&dir).unwrap(), None);
        std::fs::write(dir.join("stamp.json"), r#"{"git_sha":"a","core_sha":"b"}"#).unwrap();
        let stamp = read_stamp(&dir).unwrap().unwrap();
        assert_eq!(
            (stamp.git_sha.as_str(), stamp.core_sha.as_str()),
            ("a", "b")
        );
        std::fs::write(dir.join("stamp.json"), "{}").unwrap();
        assert!(read_stamp(&dir).is_err());
        std::fs::remove_dir_all(&dir).unwrap();
    }

    #[test]
    fn set_parses_json_or_text() {
        assert_eq!(
            parse_set("hw_model=iPhone15,4").unwrap(),
            ("hw_model".into(), json!("iPhone15,4"))
        );
        assert_eq!(
            parse_set("display={\"refresh_hz\":60}").unwrap().1,
            json!({"refresh_hz": 60})
        );
        assert!(parse_set("nokey").is_err());
    }
}
