# ios-runner: scenarios and ops

The scenario steps, the runner ops they become and the `[targets]` they need. Read it before a change to `translate.py`, a step or an op.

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
| `key` | the same key on a hardware keyboard: an iPhone arm answers `cmd+k`, `cmd+a` and `return` (a bare `return` is a typed newline, `via: "text"`, where the arm file says `text_return`). `expect: "dismiss"` is checked, over the upper half of the screen (clear of the keyboard), and fails the test |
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
