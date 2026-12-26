# ios-runner: agent notes

The phone lane's driver (plan row `nl-harness-ios`): one XCUITest bundle that drives any iPhone arm by bundle id, from the
scenario files the Mac driver reads (docs/PROTOCOL.md sections 2 to 4). The Xcode project is generated from `project.yml` by
XcodeGen and never committed. Every xcodebuild, xctrace and devicectl step runs inside `scripts/apple-slot`; the scripts
below are meant to be called from it (`make ios-selftest`, `make measure LANE=phone`).

## Parts

| File | Does |
|-|-|
| `Sources/LabScenarioTests.swift` | The test: launches `XCUIApplication(bundleIdentifier:)` with `--lab-reset`, `--lab-goto`, `--lab-control`, plays the ops, attaches `ops.json` and the `snap` frames |
| `Sources/LabA11yTests.swift` | The automatic items of `spec/a11y.md` over the XCUITest snapshot, judged by `harness/labdrive/Sources/LabdriveCore/A11y.swift` (A8 is n/a: the snapshot has no heading trait) |
| `Scripts/run.sh` | `generate`, `build` (signed build-for-testing), `play` (one scenario on one app), `a11y` (`--bundle ID [--arm arm-ios.toml] --out DIR`; the phone must be unlocked), `selftest` |
| `Scripts/translate.py` | Shared scenario steps plus an arm's targets into runner ops |
| `Scripts/hitches.py` | The Animation Hitches table of a trace, counted inside the scenario's window |
| `Scripts/measure.sh` | The phone lane of `make measure`: rounds, gates, controls, results through `sampler record|control` |
| `frames.json` | The pass for the blind rating's pictures, in the scenarios' step format; outside `spec/scenarios`, so no driver measures it |
| `Scripts/runner.test.sh` | Hermetic tests (part of `make check-fast` through `ios-lint`): phone resolution, the hitch counter, the pending path, trace hygiene (stand-in xcrun) |
| `selftest/settings-swipes.json` | 10 swipes against the system Settings app |
| `scripts/ios-device.sh` | The paired phone: `udid`, `id`, `product`, `status`; reachable means paired and not "unavailable" |

## Scenarios and ops

The scenarios are the shared steps of `spec/arm-toml.md`. `Scripts/translate.py` turns one into the runner's ops on the
host, with the `[targets]` of the arm's `arm-ios.toml`; a target the arm does not place leaves the cell pending, named.
A hello twin (`hello_of`) plays each scenario up to its first step that needs a target, and has only the KPI cells of the
steps it plays (`translate.py --kpis`): no run, mark or control for the others, and no frames.

| step | on the phone |
|-|-|
| `reset`, `launch` | the `launch` object: `--lab-reset` only after `reset` |
| `wait_ready` | waits until the screen stands still for 0.5 s (the bundle reads no signpost and none of the app's files) |
| `goto`, `click` | a tap, or a double tap for `clicks` 2; `watch` and `expect` are not checked |
| `wheel` | upward swipes over the target, each at the speed of the `pulse_s` swing from `velocity` to `floor` as it starts, for `seconds` or to the end (looked for on every fifth swipe), between `scroll-start` and `scroll-end`. With `until` the limit is 1500 s, not the scenario's, and a pass that hits it fails the test (`run.sh play` exits 5, no retry, the cells "not run") |
| `key` | the same key on a hardware keyboard: an iPhone arm answers `cmd+k`, `cmd+a` and `return`. `expect: "dismiss"` is checked, over the upper half of the screen (clear of the keyboard), and fails the test |
| `drag` | a 600 ms long press, then the drag |
| `settle`, `type`, `snap` | `wait`, one character each `interval_ms`, a PNG |

The runner JSON is `{"id", "launch": {"reset", "goto", "args": []}, "ops": [...]}` (`selftest/` is written in it by hand).
Coordinates are window fractions (0 to 1). The runner fails on an unknown op.

| op | fields |
|-|-|
| `wait` | `ms` |
| `cpu` | `ms`: a wait the app's CPU time is measured over, once per run (the settle that times `idle-cpu`) |
| `wait_ready` | `timeout_s` (30) |
| `tap` | `x`, `y`, `clicks` (2 is a double tap) |
| `press` | `x`, `y`, `ms` |
| `drag` | `from` [x, y], `to` [x, y], `ms` or `velocity` (points per second), `hold_ms` |
| `swipe` | `dir` up, down, left, right; optional `from`, `to`, `velocity` (default 1500) |
| `key` | `key`, `modifiers` |
| `type` | `text`, `interval_ms` |
| `snap` | `name`: a PNG of the app, status bar cropped, saved as results/<campaign>/frames/phone/<arm>/<scenario>-<name>.png (the frames pass: <name>.png) |
| `mark` | `name`: `scroll-start` and `scroll-end` bound the window the hitch table is counted in; without them the window is the first op to the last |
| `repeat` | `n`, `ops` |
| `wheel` | `from`, `to`, `seconds`, `velocity`, `floor`, `pulse_s`, optional `until: "end"` |

`ops.json` (the run's log, mach_continuous_time ms, the clock of the trace epoch) holds `swipes`, `marks`, `launch_ms`
and every op's start and end.

## The lane around the runs

- Before round 1 `measure.sh` marks an arm pending whose install is not the campaign's: the version devicectl reports differs
  from `scripts/arms.sh version`, or the LabSha `scripts/ios-deploy.sh` recorded for it (devicectl reads no Info.plist key)
  differs from HEAD in the arm's directory, `core` or `tokens`.
- After the rounds and controls, one `frames.json` pass per scheme (light, dark) and full arm, without gates:
  `<screen>-<scheme>.png` (photos, board, reader, theme) in `results/<campaign>/frames/phone/<arm>/`, the Mac frames' names.
  Each pass launches on Theme: a screen reached by its tab has a large title, which moves the targets. A frame not taken, or a
  scheme that did not change, is in `lane.json` `frames_missing`.
- `idle-cpu` is XCTest's `XCTCPUMetric(application:)` over the 60 s settle of s03: CPU time over the wait, in percent of one
  core, read from the run's `metrics.json` (`xcresulttool get test-results metrics`). Seen on the simulator: an idle app near 0.

## What an arm's port writes

The phone side of the port (docs/PROTOCOL.md section 4) writes `Documents/lab/results.jsonl`, rewritten by every launch;
`devicectl device copy from --domain-type appDataContainer` reads it (only Library, Documents and tmp are readable).
One `{"signpost": name, "t": mach_continuous_time ms}` line each (`LabKit/Port/Stamps.swift` in the Swift arm):
`exec` (the kernel's process start time: the runner's own stamp before `launch()` would add XCUITest's launch overhead),
`lab.ready`, `lab.presented` and, under the stall control, `lab.stall` per forced stall. `ops.json` is on the same
clock, and `measure.sh` derives from the two:

| KPI | From |
|-|-|
| `cold-start`, `warm-start` | first `lab.ready` - `exec` |
| `tti` | first `lab.presented` after the first scripted tap or key - first `lab.ready`; it holds the runner's `wait_ready` stillness wait (0.5 s or more), the same for every arm |
| `key-to-screen` | per typed character: first `lab.presented` before the next - the time the runner called `typeText`, which holds XCUITest's synthesis delay |
| stall control, expected count | `lab.stall` lines inside the scroll window |

`scroll-p95` (the in-app presented series, instrument B) has no writer yet, so it stays pending; an arm that adds one
writes `{"kpi": "scroll-p95", "unit": "ms", "samples": [..]}`.

The memory KPIs (`idle-mem`, `mem-10k`, `mem-retained`) are not in this file. Every phone arm writes
`Documents/lab-footprint.jsonl`: starting over at each launch, one `{"t": <mach_continuous_time ms>, "mib": <phys_footprint>}`
line a second, off the main thread. `measure.sh` takes the last line before the run's last op ended (`mem-10k` adds the
run's peak, `mem-retained` subtracts the round's `idle-mem`).

`hitch-ratio` is never in this file: the runner records it from xctrace (ms of hitch per second of the scroll window; the
stall control counts hitch events of 25 ms or more).

## Rules

- Environment reaches the bundle as `TEST_RUNNER_LAB_*` (xcodebuild strips the prefix). The bundle runs on the phone and
  reads no host path, so the scenario JSON travels in `LAB_SCENARIO`.
- A phone away is "pending" with the reason on every cell, exit 0 (`run.sh play` exits 4, `measure.sh` marks and exits 0).
  A missing scenario file or a KPI the arm did not report leaves its cell pending too. A runner failure twice is "not run".
  A run gate that fails twice rejects the run under `campaign-<n>`; any other tag keeps it and writes the gate on its lines.
- `sampler gates` runs on the host. The phone's own power, thermal and Low Power Mode are not read (devicectl does not
  expose them): set them by hand and note it in the campaign. The phone env keeps the host's power, thermal and load
  fields; `hw_model` is the phone's and `display` is null.
- A lost phone leaves `xcodebuild test-without-building` waiting for ever: `run.sh` kills it `LAB_RUN_MARGIN` s (300) past the
  scenario's length (with `--hitches` plus `LAB_ATTACH_WAIT`; the a11y walk: past 300 s), and `measure.sh` counts that as a runner failure.
- xctrace attaches to a device process by name, not pid; `run.sh` resolves the name from the app's install path. The test
  holds `LAB_ATTACH_WAIT` seconds (8) after launch so the recorder attaches before the first op.
- Traces: a recording's scratch (15-20 GiB) goes to a folder of the run's own and is removed with it; a killed run's folder goes to a later
  recording's sweep once it is over an hour old and no process holds it (`scripts/xctrace-scratch.sh`); `hitches.json` and `hitches.xml` are kept, the recording itself only with `--keep-trace`.
- Frames are cropped 170 px top and bottom (the status bar shows the owner's other apps; the repo is public).
- No phone, host or account names in files: the selftest and fixtures use synthetic ids.
