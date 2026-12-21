# ios-runner: agent notes

The phone lane's driver (plan row `nl-harness-ios`): one XCUITest bundle that drives any iPhone arm by bundle id, from the
scenario files the Mac driver reads (docs/PROTOCOL.md sections 2 to 4). The Xcode project is generated from `project.yml` by
XcodeGen and never committed. Every xcodebuild, xctrace and devicectl step runs inside `scripts/apple-slot`; the scripts
below are meant to be called from it (`make ios-selftest`, `make measure LANE=phone`).

## Parts

| File | Does |
|-|-|
| `Sources/LabScenarioTests.swift` | The test: launches `XCUIApplication(bundleIdentifier:)` with `--lab-reset`, `--lab-goto`, `--lab-control`, plays the ops, attaches `ops.json` and the `snap` frames |
| `Scripts/run.sh` | `generate`, `build` (signed build-for-testing), `play` (one scenario on one app), `selftest` |
| `Scripts/hitches.py` | The Animation Hitches table of a trace, counted inside the scenario's window |
| `Scripts/measure.sh` | The phone lane of `make measure`: rounds, gates, controls, results through `sampler record|control` |
| `Scripts/runner.test.sh` | Hermetic tests (part of `make check-fast` through `ios-lint`): phone resolution, the hitch counter, the pending path, trace hygiene (stand-in xcrun) |
| `selftest/settings-swipes.json` | 10 swipes against the system Settings app |
| `scripts/ios-device.sh` | The paired phone: `udid`, `id`, `product`, `status`; reachable means paired and not "unavailable" |

## Ops the runner plays

A scenario is `{"id", "launch": {"reset": true, "goto": "photos", "args": []}, "ops": [...]}`. `reset` defaults to true
(`--lab-reset`); a warm scenario sets it false. Coordinates are window fractions (0 to 1). The runner takes the subset of the
Mac driver's vocabulary that a touch screen can play and fails on any other op name.

| op | fields |
|-|-|
| `wait` | `ms` |
| `tap` | `x`, `y` |
| `press` | `x`, `y`, `ms` |
| `drag` | `from` [x, y], `to` [x, y], `ms` or `velocity` (points per second) |
| `swipe` | `dir` up, down, left, right; optional `from`, `to`, `velocity` (default 1500) |
| `type` | `text` |
| `snap` | `name`: a PNG of the app, status bar cropped, saved as results/<campaign>/frames/phone/<arm>/<scenario>-<name>.png |
| `mark` | `name`: `scroll-start` and `scroll-end` bound the window the hitch table is counted in; without them the window is the first op to the last |
| `repeat` | `n`, `ops` |

`ops.json` (the run's log, mach_continuous_time ms, the clock of the trace epoch) holds `swipes`, `marks`, `launch_ms`
and every op's start and end.

## What an arm's port writes

The phone side of the port (docs/PROTOCOL.md section 4) writes `Documents/lab/results.jsonl`, rewritten by every launch;
`devicectl device copy from --domain-type appDataContainer` reads it (only Library, Documents and tmp are readable).
One JSON object per line:

- a run: `{"kpi": "mem-10k", "unit": "MiB", "samples": [..], "value": optional}`; the KPI ids are `harness/sampler/src/kpi.rs`'s.
  `scroll-p95` here is the in-app presented series (instrument B).
- a control reading: `{"control": "stall", "expected": 40}`, the stalls the core forced in that run.

`hitch-ratio` is never in this file: the runner records it from xctrace (ms of hitch per second of the scroll window; the
stall control counts hitch events of 25 ms or more).

## Rules

- Environment reaches the bundle as `TEST_RUNNER_LAB_*` (xcodebuild strips the prefix). The bundle runs on the phone and
  reads no host path, so the scenario JSON travels in `LAB_SCENARIO`.
- A phone away is "pending" with the reason on every cell, exit 0 (`run.sh play` exits 4, `measure.sh` marks and exits 0).
  A missing scenario file or a KPI the arm did not report leaves its cell pending too. A runner failure twice is "not run".
- `sampler gates` runs on the host. The phone's own power, thermal and Low Power Mode are not read (devicectl does not
  expose them): set them by hand and note it in the campaign. The phone env keeps the host's power, thermal and load
  fields; `hw_model` is the phone's and `display` is null.
- xctrace attaches to a device process by name, not pid; `run.sh` resolves the name from the app's install path. The test
  holds `LAB_ATTACH_WAIT` seconds (8) after launch so the recorder attaches before the first op.
- Traces: a recording writes its scratch to the run's own `xctrace-tmp`, never TMPDIR (xctrace would leave 15-20 GiB there), and
  the recording is dropped once its table is exported (a killed run drops it too); `hitches.json` and `hitches.xml` are kept.
- Frames are cropped 170 px top and bottom (the status bar shows the owner's other apps; the repo is public).
- No phone, host or account names in files: the selftest and fixtures use synthetic ids.
