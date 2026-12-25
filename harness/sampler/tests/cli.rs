//! The sampler as a process: the footprint ballast read through `watch`, the fixture campaigns through the report-data door,
//! and the record, control, pack, env and gates commands end to end.

#![allow(clippy::unwrap_used, clippy::expect_used)] // an integration test: a panic is its failure report

use serde_json::Value;
use std::io::{BufRead, BufReader, Write};
use std::path::{Path, PathBuf};
use std::process::{Command, Output, Stdio};

fn sampler(args: &[&str]) -> Output {
    Command::new(env!("CARGO_BIN_EXE_sampler"))
        .args(args)
        .output()
        .expect("run sampler")
}

fn text(o: &Output) -> String {
    format!(
        "{}{}",
        String::from_utf8_lossy(&o.stdout),
        String::from_utf8_lossy(&o.stderr)
    )
}

fn fixtures() -> PathBuf {
    Path::new(env!("CARGO_MANIFEST_DIR")).join("tests/fixtures")
}

fn copy_dir(from: &Path, to: &Path) {
    std::fs::create_dir_all(to).unwrap();
    for e in std::fs::read_dir(from).unwrap() {
        let e = e.unwrap();
        let dest = to.join(e.file_name());
        if e.file_type().unwrap().is_dir() {
            copy_dir(&e.path(), &dest);
        } else {
            std::fs::copy(e.path(), dest).unwrap();
        }
    }
}

/// A scratch results dir holding a copy of one fixture campaign.
fn scratch(campaign: &str) -> tempfile::TempDir {
    let d = tempfile::tempdir().unwrap();
    copy_dir(&fixtures().join(campaign), &d.path().join(campaign));
    copy_dir(&fixtures().join("arms"), &d.path().join("arms"));
    d
}

fn read_json(p: &Path) -> Value {
    serde_json::from_str(&std::fs::read_to_string(p).unwrap()).unwrap()
}

fn median_footprint(file: &Path) -> f64 {
    let mut v: Vec<f64> = std::fs::read_to_string(file)
        .unwrap()
        .lines()
        .map(|l| {
            serde_json::from_str::<Value>(l).unwrap()["footprint_mib"]
                .as_f64()
                .unwrap()
        })
        .collect();
    assert!(v.len() >= 5, "too few ticks: {}", v.len());
    v.sort_by(f64::total_cmp);
    v[v.len() / 2]
}

#[test]
fn a_200_mb_ballast_reads_as_200_mb_within_10_percent() {
    let mut child = Command::new(env!("CARGO_BIN_EXE_sampler-ballast"))
        .stdin(Stdio::piped())
        .stdout(Stdio::piped())
        .spawn()
        .unwrap();
    let mut out = BufReader::new(child.stdout.take().unwrap());
    let mut line = String::new();
    out.read_line(&mut line).unwrap();
    assert_eq!(line.trim(), "ready");
    let pid = child.id().to_string();
    let d = tempfile::tempdir().unwrap();

    let before = d.path().join("before.jsonl");
    let o = sampler(&[
        "watch",
        "--pid",
        &pid,
        "--family",
        "single",
        "--interval-ms",
        "100",
        "--seconds",
        "1",
        "--out",
        before.to_str().unwrap(),
    ]);
    assert!(o.status.success(), "{}", text(&o));

    writeln!(child.stdin.as_mut().unwrap(), "alloc 200").unwrap();
    line.clear();
    out.read_line(&mut line).unwrap();
    assert_eq!(line.trim(), "done");

    let after = d.path().join("after.jsonl");
    let o = sampler(&[
        "watch",
        "--pid",
        &pid,
        "--family",
        "single",
        "--interval-ms",
        "100",
        "--seconds",
        "1",
        "--out",
        after.to_str().unwrap(),
    ]);
    assert!(o.status.success(), "{}", text(&o));
    child.kill().unwrap();
    child.wait().unwrap();

    let rise = median_footprint(&after) - median_footprint(&before);
    assert!(
        (180.0..=220.0).contains(&rise),
        "footprint rose {rise:.1} MiB for a 200 MiB ballast"
    );
    // The ticks carry the three fields of the row.
    let first: Value = serde_json::from_str(
        std::fs::read_to_string(&after)
            .unwrap()
            .lines()
            .next()
            .unwrap(),
    )
    .unwrap();
    assert!(first["t_ms"].is_f64() && first["footprint_mib"].is_f64() && first["cpu_s"].is_f64());
}

#[test]
fn cef_family_sums_the_child_tree_and_single_does_not() {
    // sh with two sleeping children: the children's footprint is part of the cef family only.
    let mut sh = Command::new("sh")
        .args(["-c", "sleep 8 & sleep 8 & wait"])
        .spawn()
        .unwrap();
    std::thread::sleep(std::time::Duration::from_millis(400));
    let pid = sh.id().to_string();
    let d = tempfile::tempdir().unwrap();
    let mut procs = Vec::new();
    for fam in ["single", "cef"] {
        let f = d.path().join(format!("{fam}.jsonl"));
        let o = sampler(&[
            "watch",
            "--pid",
            &pid,
            "--family",
            fam,
            "--interval-ms",
            "100",
            "--seconds",
            "0.3",
            "--out",
            f.to_str().unwrap(),
        ]);
        assert!(o.status.success(), "{}", text(&o));
        let l: Value =
            serde_json::from_str(std::fs::read_to_string(&f).unwrap().lines().next().unwrap())
                .unwrap();
        procs.push(l["procs"].as_u64().unwrap());
    }
    Command::new("pkill").args(["-P", &pid]).status().unwrap();
    sh.kill().unwrap();
    sh.wait().unwrap();
    assert_eq!(procs[0], 1);
    assert_eq!(procs[1], 3, "sh and its two sleeps");
}

#[test]
fn watch_of_a_missing_pid_fails_and_wry_needs_a_baseline() {
    let d = tempfile::tempdir().unwrap();
    let f = d.path().join("x.jsonl");
    let o = sampler(&[
        "watch",
        "--pid",
        "2147483000",
        "--family",
        "single",
        "--seconds",
        "1",
        "--out",
        f.to_str().unwrap(),
    ]);
    assert_eq!(o.status.code(), Some(2));
    let o = sampler(&[
        "watch",
        "--pid",
        "1",
        "--family",
        "wry",
        "--seconds",
        "1",
        "--out",
        f.to_str().unwrap(),
    ]);
    assert_eq!(o.status.code(), Some(2));
    assert!(text(&o).contains("--baseline"));
}

#[test]
fn report_data_refuses_a_mixed_campaign_and_names_core_sha() {
    let d = scratch("fixture-mixed");
    let o = sampler(&[
        "report-data",
        "--campaign",
        "fixture-mixed",
        "--results",
        d.path().to_str().unwrap(),
    ]);
    assert_eq!(o.status.code(), Some(1), "{}", text(&o));
    let t = text(&o);
    assert!(t.contains("core_sha"), "{t}");
    assert!(
        !t.contains("dataset_hash") && !t.contains("rune_rev"),
        "{t}"
    );
    assert!(!d.path().join("fixture-mixed/summary.json").exists());
}

#[test]
fn report_data_writes_the_summary_of_a_clean_campaign() {
    let d = scratch("fixture-clean");
    let o = sampler(&[
        "report-data",
        "--campaign",
        "fixture-clean",
        "--results",
        d.path().to_str().unwrap(),
    ]);
    assert_eq!(o.status.code(), Some(0), "{}", text(&o));
    let s = read_json(&d.path().join("fixture-clean/summary.json"));
    assert_eq!(s["core_sha"], "c0ffee0");
    // Not a campaign-<n> tag: the summary says so.
    assert_eq!(s["snapshot"], true);

    let cell = |arm: &str, kpi: &str| {
        s["cells"]
            .as_array()
            .unwrap()
            .iter()
            .find(|c| c["arm"] == arm && c["kpi"] == kpi)
            .cloned()
            .unwrap()
    };
    let size = cell("tauri-cef", "bundle-size");
    assert_eq!(
        (
            size["status"].as_str(),
            size["n"].as_u64(),
            size["median"].as_f64()
        ),
        (Some("ok"), Some(3), Some(301.0))
    );
    assert_eq!(size["iqr"].as_f64(), Some(1.0));
    let mem = cell("rune-mac", "mem-10k");
    assert_eq!(
        (mem["status"].as_str(), mem["median"].as_f64()),
        (Some("ok"), Some(502.0))
    );
    let scroll = cell("rune-mac", "scroll-p95");
    assert_eq!(scroll["status"], "not run");
    assert_eq!(scroll["reason"], "session gate failed: occlusion");

    let cmp = |kpi: &str| {
        s["comparisons"]
            .as_array()
            .unwrap()
            .iter()
            .find(|c| c["kpi"] == kpi)
            .cloned()
            .unwrap()
    };
    // Arms sort by name: A is rune-mac. 41 against 301, disjoint intervals, a huge gap, lower is better: A.
    assert_eq!(cmp("bundle-size")["call"], "A");
    // 528 against 502: disjoint intervals but a 4.9 % gap: no call, and a guard in the agent lane.
    let m = cmp("mem-10k");
    assert_eq!(
        (m["call"].as_str(), m["basis"].as_str()),
        (Some("no call"), Some("guard"))
    );

    // Byte for byte reproducible.
    let first = std::fs::read(d.path().join("fixture-clean/summary.json")).unwrap();
    sampler(&[
        "report-data",
        "--campaign",
        "fixture-clean",
        "--results",
        d.path().to_str().unwrap(),
    ]);
    assert_eq!(
        first,
        std::fs::read(d.path().join("fixture-clean/summary.json")).unwrap()
    );
}

#[test]
fn the_summary_holds_every_source_and_keeps_twins_out_of_comparisons() {
    let d = scratch("fixture-clean");
    let o = sampler(&[
        "report-data",
        "--campaign",
        "fixture-clean",
        "--results",
        d.path().to_str().unwrap(),
    ]);
    assert_eq!(o.status.code(), Some(0), "{}", text(&o));
    let s = read_json(&d.path().join("fixture-clean/summary.json"));
    let cell = |lane: &str, arm: &str, kpi: &str| {
        s["cells"]
            .as_array()
            .unwrap()
            .iter()
            .find(|c| c["lane"] == lane && c["arm"] == arm && c["kpi"] == kpi)
            .cloned()
            .unwrap_or_else(|| panic!("no cell {lane} {arm} {kpi}"))
    };
    let status = |c: &Value| c["status"].as_str().unwrap().to_string();

    let change = cell("agent", "rune-mac", "change-cost");
    assert_eq!(change["median"], 289.0);
    assert_eq!(
        change["detail"],
        serde_json::json!({"files": 2.0, "lines": 289.0, "minutes": 10.9})
    );

    let none = cell("agent", "rune-mac", "hot-reload");
    assert_eq!(
        (
            status(&none).as_str(),
            &none["median"],
            &none["detail"]["hot_reload"]
        ),
        ("ok", &Value::Null, &Value::from("none"))
    );
    assert_eq!(cell("agent", "tauri-cef", "hot-reload")["median"], 1.4);

    // The walker's file and the owner's items: 10 + 6 pass of 20 judged.
    let vo = cell("owner", "rune-mac", "voiceover");
    assert_eq!(
        (status(&vo).as_str(), &vo["median"]),
        ("ok", &Value::from(16.0))
    );
    assert_eq!(vo["detail"]["automatic"]["na"], 1);
    assert_eq!(vo["detail"]["manual"]["fail"], 1);
    // No file in the agent lane: the recorded run's samples.
    assert_eq!(cell("agent", "tauri-cef", "voiceover")["median"], 17.0);
    let phone = cell("phone", "rune-ios", "voiceover");
    assert_eq!(status(&phone), "pending");
    assert!(phone["reason"].as_str().is_some());

    // No walk in the owner lane: the owner's 8 items alone, "pending".
    let manual = cell("owner", "tauri-cef", "voiceover");
    assert_eq!(
        (status(&manual).as_str(), &manual["median"]),
        ("pending", &Value::from(8.0))
    );
    // The repeat is not counted again; it agrees on native, density, not on calm or polish.
    let blind = cell("owner", "rune-mac", "blind-rating");
    assert_eq!(
        blind["detail"]["wins"],
        serde_json::json!({"calm": 0, "density": 0, "native": 1, "polish": 1})
    );
    assert_eq!(blind["detail"]["ties"]["density"], 1);
    assert_eq!(
        s["rating_agreement"]["native"],
        serde_json::json!({"same": 1, "total": 1})
    );
    assert_eq!(s["rating_agreement"]["calm"]["same"], 0);
    assert_eq!(
        status(&cell("owner", "rune-ios", "blind-rating")),
        "pending"
    );

    // 502 over the twin's 100.
    assert_eq!(cell("agent", "rune-mac", "mem-10k")["over_twin"], 402.0);
    assert_eq!(
        cell("agent", "tauri-cef", "mem-10k")["over_twin"],
        Value::Null
    );
    for c in s["comparisons"].as_array().unwrap() {
        for side in ["a", "b"] {
            assert!(!c[side].as_str().unwrap().ends_with("-hello"), "{c}");
        }
    }

    // Never absent: a KPI nothing recorded is a cell with a status and a reason.
    let missing = cell("agent", "tauri-cef", "build-clean");
    assert_eq!(
        (status(&missing).as_str(), missing["reason"].as_str()),
        ("pending", Some("no run recorded"))
    );
    assert_eq!(status(&cell("phone", "rune-ios", "cold-start")), "pending");
    assert_eq!(
        status(&cell("agent", "rune-mac-hello", "bundle-size")),
        "pending"
    );
}

#[test]
fn ratings_of_another_set_are_refused() {
    let d = scratch("fixture-clean");
    let file = d.path().join("fixture-clean/rating/ratings.json");
    let other = std::fs::read_to_string(&file)
        .unwrap()
        .replace("00000002.png", "00000009.png");
    std::fs::write(&file, other).unwrap();
    let o = sampler(&[
        "report-data",
        "--campaign",
        "fixture-clean",
        "--results",
        d.path().to_str().unwrap(),
    ]);
    assert_eq!(o.status.code(), Some(1), "{}", text(&o));
    assert!(text(&o).contains("rating-key.json"), "{}", text(&o));
}

#[test]
fn record_control_pack_and_summary_end_to_end() {
    let d = scratch("fixture-clean");
    let r = d.path().to_str().unwrap().to_string();
    let rec = |extra: &[&str]| {
        let mut a = vec![
            "record",
            "--campaign",
            "fixture-clean",
            "--lane",
            "owner",
            "--arm",
            "swift-mac",
            "--env",
            "a",
            "--results",
            &r,
        ];
        a.extend_from_slice(extra);
        sampler(&a)
    };
    // 5 idle-mem runs and a failed ballast control: not comparable.
    for v in ["100", "101", "102", "103", "104"] {
        let o = rec(&[
            "--kpi",
            "idle-mem",
            "--unit",
            "MiB",
            "--samples",
            &format!("[{v}]"),
        ]);
        assert!(o.status.success(), "{}", text(&o));
    }
    let o = sampler(&[
        "control",
        "--campaign",
        "fixture-clean",
        "--lane",
        "owner",
        "--arm",
        "swift-mac",
        "--env",
        "a",
        "--results",
        &r,
        "--kind",
        "ballast",
        "--baseline",
        "100",
        "--observed",
        "150",
    ]);
    assert!(o.status.success(), "{}", text(&o));
    assert!(text(&o).contains("\"pass\":false"));
    // A rejected run is counted; a bad env is refused at record time.
    let o = rec(&["--kpi", "idle-cpu", "--rejected", "--reason", "gate load"]);
    assert!(o.status.success(), "{}", text(&o));
    assert_eq!(
        rec(&[
            "--kpi",
            "loc",
            "--unit",
            "lines",
            "--samples",
            "[1]",
            "--env",
            "nope"
        ])
        .status
        .code(),
        Some(2)
    );

    let s = |args: &[&str]| {
        sampler(
            &[
                &[
                    "report-data",
                    "--campaign",
                    "fixture-clean",
                    "--results",
                    &r,
                ],
                args,
            ]
            .concat(),
        )
    };
    assert!(s(&[]).status.success());
    let sum = read_json(&d.path().join("fixture-clean/summary.json"));
    let find = |kpi: &str| {
        sum["cells"]
            .as_array()
            .unwrap()
            .iter()
            .find(|c| c["arm"] == "swift-mac" && c["kpi"] == kpi)
            .cloned()
            .unwrap()
    };
    assert_eq!(find("idle-mem")["status"], "not comparable");
    assert_eq!(find("idle-cpu")["rejected"], 1);

    // Packing keeps the summary identical and leaves no plain files.
    let before = std::fs::read(d.path().join("fixture-clean/summary.json")).unwrap();
    let o = sampler(&["pack", "--campaign", "fixture-clean", "--results", &r]);
    assert!(o.status.success(), "{}", text(&o));
    assert!(
        d.path()
            .join("fixture-clean/owner/swift-mac/idle-mem.jsonl.gz")
            .exists()
    );
    assert!(
        !d.path()
            .join("fixture-clean/owner/swift-mac/idle-mem.jsonl")
            .exists()
    );
    assert!(s(&[]).status.success());
    assert_eq!(
        before,
        std::fs::read(d.path().join("fixture-clean/summary.json")).unwrap()
    );
}

#[test]
fn env_writes_the_fields_of_the_protocol() {
    let repo = Path::new(env!("CARGO_MANIFEST_DIR")).join("../..");
    let d = tempfile::tempdir().unwrap();
    let out = d.path().join("env/run1.json");
    let o = sampler(&[
        "env",
        "--out",
        out.to_str().unwrap(),
        "--repo",
        repo.to_str().unwrap(),
        "--set",
        "hw_model=iPhone15,4",
    ]);
    assert!(o.status.success(), "{}", text(&o));
    let e = read_json(&out);
    for k in [
        "git_sha",
        "core_sha",
        "dataset_hash",
        "rune_rev",
        "toolchain",
        "hw_model",
        "display",
        "power_source",
        "thermal_state",
        "load_avg",
        "uptime_s",
    ] {
        assert!(e.get(k).is_some(), "missing {k}");
    }
    assert_eq!(e["id"], "run1");
    assert_eq!(e["hw_model"], "iPhone15,4");
    assert_eq!(e["dataset_hash"].as_str().unwrap().len(), 64);
    assert_eq!(e["git_sha"].as_str().unwrap().len(), 40);
}

#[test]
fn a_run_line_carries_the_gate_baseline_of_its_env() {
    let d = tempfile::tempdir().unwrap();
    let results = d.path().to_str().unwrap().to_string();
    let env_dir = d.path().join("c/env");
    std::fs::create_dir_all(&env_dir).unwrap();
    std::fs::write(
        env_dir.join("run1.json"),
        r#"{"id":"run1","gate_baseline_cpu":104.5,"gate_baseline_n":4}"#,
    )
    .unwrap();
    let rec = |extra: &[&str]| {
        let mut a = vec![
            "record",
            "--campaign",
            "c",
            "--lane",
            "agent",
            "--arm",
            "swift-mac",
            "--kpi",
            "idle-cpu",
            "--env",
            "run1",
            "--results",
            &results,
        ];
        a.extend_from_slice(extra);
        let o = sampler(&a);
        assert!(o.status.success(), "{}", text(&o));
    };
    rec(&["--unit", "%", "--samples", "[1]"]);
    rec(&["--rejected", "--reason", "gate baseline"]);
    rec(&["--status", "not run", "--reason", "no app"]);
    let lines: Vec<serde_json::Value> =
        std::fs::read_to_string(d.path().join("c/agent/swift-mac/idle-cpu.jsonl"))
            .unwrap()
            .lines()
            .map(|l| serde_json::from_str(l).unwrap())
            .collect();
    for run in &lines[..2] {
        assert_eq!(run["gate_baseline_cpu"], 104.5);
        assert_eq!(run["gate_baseline_n"], 4);
    }
    // A mark is no run: nothing to carry.
    assert!(lines[2].get("gate_baseline_cpu").is_none());
}

#[test]
fn a_gate_check_writes_its_baseline_into_the_env_file_or_clears_it() {
    let d = tempfile::tempdir().unwrap();
    let file = d.path().join("run1.json");
    let read = || -> serde_json::Value {
        serde_json::from_str(&std::fs::read_to_string(&file).unwrap()).unwrap()
    };
    std::fs::write(&file, r#"{"id":"run1"}"#).unwrap();
    sampler::env::set_gate_baseline(&file, Some((104.5, 4))).unwrap();
    assert_eq!(read()["gate_baseline_cpu"], 104.5);
    assert_eq!(read()["gate_baseline_n"], 4);
    sampler::env::set_gate_baseline(&file, None).unwrap();
    assert_eq!(read(), serde_json::json!({"id": "run1"}));
}

#[test]
fn a_gate_check_that_errors_leaves_no_earlier_baseline_in_the_env_file() {
    let d = tempfile::tempdir().unwrap();
    // A directory where the baseline file belongs: reading it fails before any gate runs.
    std::fs::create_dir_all(d.path().join("basalt-native-lab/gate-baseline")).unwrap();
    let file = d.path().join("run2.json");
    std::fs::write(&file, r#"{"gate_baseline_cpu":120.0,"gate_baseline_n":4}"#).unwrap();
    let o = Command::new(env!("CARGO_BIN_EXE_sampler"))
        .args(["gates", "--repo", ".", "--env", file.to_str().unwrap()])
        .env("XDG_CONFIG_HOME", d.path())
        .output()
        .unwrap();
    assert_eq!(o.status.code(), Some(2), "{}", text(&o));
    let env: serde_json::Value =
        serde_json::from_str(&std::fs::read_to_string(&file).unwrap()).unwrap();
    assert_eq!(env, serde_json::json!({}));
}

#[test]
fn gates_exit_3_and_name_the_gate_when_one_fails() {
    // The session gate cannot pass without a probe build in a bare checkout; point it at an empty repo with a failing make target.
    let d = tempfile::tempdir().unwrap();
    std::fs::write(
        d.path().join("Makefile"),
        "session-check:\n\t@echo 'session-check: FAIL events (0/100)'; exit 1\n",
    )
    .unwrap();
    let o = sampler(&[
        "gates",
        "--session",
        "--load-secs",
        "1",
        "--repo",
        d.path().to_str().unwrap(),
    ]);
    let t = text(&o);
    // On a host that is not on AC, in Low Power Mode, hot or busy an earlier gate fails first: the exit is 3 either way and a gate is named.
    assert_eq!(o.status.code(), Some(3), "{t}");
    assert!(t.contains("gate "), "{t}");
}
