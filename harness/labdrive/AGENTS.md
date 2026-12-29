# labdrive: agent notes

The Mac driver of docs/PROTOCOL.md section 4: it starts an arm, posts CGEvents by window fractions and times frames from a ScreenCaptureKit stream.
Arm-blind: it knows an arm by its arm file (`spec/arm-toml.md`) and the port, nothing else. Ops and targets: `spec/arm-toml.md`.

## Commands

`make labdrive` builds and installs `$BASALT_LAB_HOME/bin/labdrive.app` (default `~/BasaltLab`) and the command `$BASALT_LAB_HOME/bin/labdrive`.

The installed driver is one for all worktrees, and any tree's build replaces it. Every verb that drives an app first says which commit built it
(`scripts/labdrive-stamp.sh`), with a `WARNING` when this tree's driver sources differ: read it before a failure is blamed on an arm.

| Command | Does |
|-|-|
| `validate <json..>` | checks scenario files |
| `run <scenario> --arm ID --lane L --out DIR` | one scenario; `<arm>-<scenario>.json` in DIR. `--arm` also takes the path of an arm file. `--ready-frame` also keeps the display frame the start ended on as `<arm>-<scenario>-ready.png`; writing it delays the steps after, so their figures are not taken from such a run |
| `snap <arm> --screen S --scheme light\|dark --out F.png` | one screen of an arm: its window cropped from the display, over a neutral backdrop of ours (light for light, dark for dark); a window over the frame (the menu bar, a banner, another window) fails it |
| `campaign --arms a,b --lane L --campaign TAG [--rounds N] [--resume] [--frames DIR]` | `make measure`: rounds, gates, controls, results; `--frames` then takes missing rating frames; `--resume` keeps a file per finished run in `results/<campaign>/resume/<lane>/` and drives only the runs without one, so an interrupted campaign goes on; pass it from the first start |
| `selftest --lane L` | counts the stalls of StallWindow; the agent lane runs `session-check` first |
| `session-check` | `scripts/session-check.sh` |
| `preflight [--needed]` | is the console clear for a GUI run: 0 clear, 3 with the reason. `--needed` is the inverted form for an Errand's `--check`: 0 while blocked, 1 once clear |
| `a11y --arm ID \| --app APP [--campaign TAG]` | the automatic items of `spec/a11y.md`: verdicts, `a11y.json` and each screen's `<screen>.tree.json` in `--out`; `--campaign` records `voiceover` |
| `signposts` | opens the live signpost stream and proves it: 0 it delivers, 3 with the reason |
| `walk BUNDLE_ID <step>` | one hand step on an open lab app (the Notification Center takes `tree` and a `click` on its own elements only), for what a scenario cannot express: `tree` (windows, sheets, an open context menu) and `menu` (the menu bar) print each element with its state and centre; `click X Y [--right] [--count N]`, `key K..`, `type TEXT`, `drag X Y X Y`, `scroll X Y POINTS` take those screen points. Needs the console; pictures are `screencapture` from the shell |
| `grants [--request]` | which grants the bundle holds; `--request` puts it into both lists of System Settings |

Exit: 0 ok, 1 the run failed, 2 usage, 3 not run here (session, grants, a target or an app that is missing), 4 a `campaign` that ran to its end and is short of cells or controls.

## The console

`run`, `snap`, `campaign` (`make measure LANE=agent|owner`), `selftest`, `session-check`, `a11y`, `walk` and the scenarios of `make arm-check` need the console: unlocked, display awake,
both grants (`a11y` needs Accessibility only), no system dialog, password prompt or System Settings window. Each stops at the preflight with the reason, exit 3; so does a prompt that comes up mid-run, and a mouse event whose point another process's window covers is not posted (`Cover.taking`). One runs per user at a time (`RunLock`); the timing ones hold 120 Hz (`Refresh`). A plan row or Issue that needs one of them says "needs the mini console".
Not needed for `validate`, `grants`, `make labdrive-test`, the phone lane or `make kpi-*`. `make session-check` calls the script directly and has no preflight.

A System Settings window is yours to quit, before every run and before any Errand: `killall 'System Settings'`. The driver brings the arm to the front itself and fails when it cannot, so leave nothing in front of it.

A lead with GUI runs runs `labdrive preflight` first. Blocked (a locked console, a system dialog, a missing grant): never raise the Errand by hand,
every row of every lead waits behind one (unlocking and dialogs are the owner's; never change lock or TCC settings):

1. `scripts/console.sh raise <issue> <attempt> "<runs>" [minutes of GUI time]`, then end the turn. The factory joins it to the Errand already open. Exit 5 (the Errand was closed or replayed; its row is dropped) or exit 6 (the reply could not be read; the row stays): raise again.
   An answer that the step is already done means the console is clear: go on to 2.
2. On the note that it is done, at once: `scripts/console.sh run <issue> -- <command>`. It holds the display awake, also while the command
   waits for the Apple slot, so the waiting rows run back to back. Several runs go in one `sh -c`; a bare `labdrive run` goes through `scripts/apple-slot`.
3. Exit 3: the console closed again (the owner's Screen Sharing session ended); raise again. A row that will not run: `scripts/console.sh drop <issue>`.

The last waiting row posts the notification the owner waits for before disconnecting. `scripts/console.sh list` shows who waits.

## Design and a11y

Before a change to the grants, the clock, the signposts, the display or the front window, Read `docs/labdrive-how.md`.

- **a11y.** `LabdriveCore/A11y.swift` judges, `AXTree.swift` reads; the ios-runner compiles the same judge, so it imports only what both platforms have. The walk needs the Accessibility grant and an
  unlocked console (a locked one answers with no window), not Screen Recording. An arm without `family` is walked as it opens; `--app` reads the arm file in the directory of the app's name.

## Definitions

Before a change to the timing, the gates or the stall control, Read `docs/labdrive-definitions.md`.

## Rules

- A script that records with `xctrace` sources `scripts/xctrace-scratch.sh`: Instruments ignores TMPDIR and leaves 15 GB at the top of the user's temp folder.
- Run `labdrive run` and `selftest` through `scripts/apple-slot` (`make measure` does): another lead's GUI run takes the front or covers the arm. `scripts/session-run.sh` takes the slot itself, so a session check waits for them; `make doctor` skips its 4 s probe while the slot is taken (the probe takes the front).
- The installed bundle is one for every worktree, and another lead's `make labdrive` replaces it. To prove a driver change, run `scripts/labdrive-build.sh` and the runs inside one `scripts/apple-slot` call.
- Plan for 9 GiB free before a pass: the session check's Instruments recording peaks near 8.5 GiB. Runs without it (`run`, `selftest --no-session-check`) move host memory by under 3 GiB.
- A campaign tag is written once per lane and arm: `campaign` refuses an arm that already has one of the lane's results files (the cost steps' files beside them do not count), unless `--resume`.
- The raw files of a campaign (arm logs, sampler ticks, one JSON per run) are in `build/measure/<campaign>/`, not in git.
- `Fixtures/StallWindow` is the selftest's window and, by its arm.toml, a small arm: `labdrive run spec/scenarios/s04-fling.json --arm harness/labdrive/Fixtures/StallWindow/arm.toml --lane agent --out <dir>`
  proves a change to the driver without a built arm.
- `Fixtures/A11yFixture` is built by `make a11y-fixture` (and `make labdrive`): `labdrive a11y --app harness/labdrive/Fixtures/A11yFixture.app` fails exactly A1, A6 and A11.
- `make labdrive-test` runs through `scripts/apple-slot --build`: an ordinary slot, not the Apple one; the installed driver's build and runs take the Apple slot.
