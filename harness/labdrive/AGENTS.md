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
| `run <scenario> --arm ID --lane L --out DIR` | one scenario; `<arm>-<scenario>.json` in DIR. `--arm` also takes the path of an arm file |
| `snap <arm> --screen S --scheme light\|dark --out F.png` | one screen of an arm |
| `campaign --arms a,b --lane L --campaign TAG [--rounds N]` | `make measure`: rounds, gates, controls, results |
| `selftest --lane L` | counts the stalls of StallWindow; the agent lane runs `session-check` first |
| `session-check` | `scripts/session-check.sh` |
| `preflight [--needed]` | is the console clear for a GUI run: 0 clear, 3 with the reason. `--needed` is for an Errand's check: 0 while blocked, 1 once clear |
| `a11y --arm ID \| --app APP [--campaign TAG]` | the automatic items of `spec/a11y.md`: verdicts, `a11y.json` and each screen's `<screen>.tree.json` in `--out`; `--campaign` records `voiceover` |
| `grants [--request]` | which grants the bundle holds; `--request` puts it into both lists of System Settings |

Exit: 0 ok, 1 the run failed, 2 usage, 3 not run here (session, grants, a target or an app that is missing).

## The console

`run`, `snap`, `campaign` (`make measure LANE=agent|owner`), `selftest`, `session-check`, `a11y` and the scenarios of `make arm-check` need the console: unlocked, display awake,
both grants (`a11y` needs Accessibility only), no system dialog and no System Settings window. Each stops at the preflight with the reason, exit 3. A plan row or Issue that needs one of them says "needs the mini console".
Not needed for `validate`, `grants`, `make labdrive-test`, the phone lane or `make kpi-*`. `make session-check` calls the script directly and has no preflight.

A System Settings window is yours to quit, before every run and before any Errand: `killall 'System Settings'`. The driver brings the arm to the front itself and fails when it cannot, so leave nothing in front of it.

A lead with several GUI runs runs `labdrive preflight` first and, if it is still blocked (a locked console, a system dialog, a missing grant), raises **one** Errand that covers all of them. Unlocking and dialogs are the owner's: never change lock or TCC settings.
The factory has no `mini` host: the command opens the mini's screen from the MacBook, so the host is `macbook`. The summary names every run, and the check runs on the mini:

```sh
factory errand raise <issue> --need hands --host macbook --cmd 'open vnc://mini' \
  --summary "Unlock the mini console and click away its dialogs for labdrive: <runs>" --tried "<the preflight's reason>" \
  --check '"${BASALT_LAB_HOME:-$HOME/BasaltLab}/bin/labdrive" preflight --needed'
```

## How it works

- **Grants.** Accessibility and Screen Recording belong to the bundle at its stable path with an identifier-only requirement. macOS judges a shell's child by
  the terminal, so `main.swift` first re-executes itself disclaimed (`Processes.swift`); then the command works from any terminal. Arms start disclaimed too.
- **Layers.** `LabdriveCore` decides (files, frame analysis, the campaign loop behind the `CampaignHost` port) and has the tests; `labdrive` holds the adapters.
- **Clock.** Everything is ms of `mach_continuous_time`. Frames carry the display time of the capture, signposts their own stamp, events the time of the post.
- **No lab.ready:** the run's error says which signposts of the arm the tap delivered, and `<id>-no-ready.png` holds the window, if there is one. A Tauri arm also writes
  `lab: lab.ready posted` to `<id>.arm.log`: the line without the signpost means the tap lost it, no line means the page never got there.
  (Seen 2 of 20 on tauri-wry s05, 2026-12-23, load 36 to 111; 120 launches did not repeat it.)
- **Capture is the display, not the window**, and runs before the exec: a stream started on a new window would miss the first frames of a launch.
- **Signposts** come live from the private LoggingSupport framework (`SignpostTap`), about 1 ms after the post. `log stream` prints signposts only while another client has them
  switched on, and `log show` and `OSLogStore` answer after 1 to 2 s. The interface can change with macOS: each run first waits for a signpost of its own, else it is "not run".
- **The display stays on** while a command runs (`main.swift`): an idle display turns off and locks the console. It does not unlock a locked one.
- **Events go nowhere else.** Before each op, and every second of a scroll, the arm must be the frontmost window, else the run fails and names who was.

- **a11y.** `LabdriveCore/A11y.swift` judges, `AXTree.swift` reads; the ios-runner compiles the same judge, so it imports only what both platforms have. The walk needs the Accessibility grant and an
  unlocked console (a locked one answers with no window), not Screen Recording. An arm without `family` is walked as it opens; `--app` reads the arm file in the directory of the app's name.

## Definitions fixed here (the protocol leaves them open)

- **Start:** the stamp before `posix_spawn` to the first display refresh at or after `lab.ready`. The refresh counts whether or not it changed the picture: an arm may
  post after its frame is up. A blank window fails the run. `reset` is `--lab-reset` on the timed launch, so every arm's cold start holds the same wipe.
- **Before a click** the window has to be still for 50 ms (2 s at most, then it goes ahead): an opening animation is no reaction.
- **Interval:** from one changed frame of the watched region to the next. A freeze that lasts to the end of the motion counts as an interval.
- **Hitch count:** intervals of 25 ms or more (docs/spikes/session.md). **Hitch ratio:** the time beyond one refresh of every interval over 1.5 refreshes, per second of motion.
- **Wheel:** 240 events a second, never under the floor speed, so a fluid arm has a new picture for every refresh.
- **Stall control:** forced stalls = changed frames / 60. The port does not report its stalls.
- **Doubled intervals** (over 1.5 refreshes, under 25 ms; `selftest` prints them) are not the wheel's doing: seen 2026-12-22/23 on a loaded host, 2.5 to
  3.5 % with and without a wheel, and the 240 Hz wheel gave StallWindow movement at each display-link tick. Most were ticks that did not fire. A hitch gate read on a loaded host proves nothing.
- **Time to interactive** holds the driver's own reaction, the same for every arm: the wake-up after `lab.ready` and the pointer's move.
- **Session check:** once a series (one `campaign`), before the first run that needs it, and once more if it fails. A green verdict holds for the series, a red one for its round. The other gates run before every run.
- **A cell with no accepted run** is "not run" with the last reason. A run that fails twice, by a gate or on its own, is recorded as rejected.
- **The ballast control** is its own short journey (Photos, 10 s), with and without the ballast.

## Rules

- A script that records with `xctrace` sources `scripts/xctrace-scratch.sh`: Instruments ignores TMPDIR and leaves 15 GB at the top of the user's temp folder.
- Run `labdrive run` and `selftest` through `scripts/apple-slot` (`make measure` does): another lead's GUI run takes the front or covers the arm. `scripts/session-run.sh` takes the slot itself, so a session check waits for them; `make doctor` skips its 4 s probe while the slot is taken (the probe takes the front).
- The installed bundle is one for every worktree, and another lead's `make labdrive` replaces it. To prove a driver change, run `scripts/labdrive-build.sh` and the runs inside one `scripts/apple-slot` call.
- Plan for 9 GiB free before a pass: the session check's Instruments recording has been seen at a 4.5 GiB step peak plus 4 GiB more in system processes, and the host swapped. Runs without it (`run`, `selftest --no-session-check`) moved host memory by under 3 GiB, no more than it moves by itself.
- A campaign tag is written once per lane and arm: `campaign` refuses a directory that exists.
- The raw files of a campaign (arm logs, sampler ticks, one JSON per run) are in `build/measure/<campaign>/`, not in git.
- `Fixtures/StallWindow` is the selftest's window and, by its arm.toml, a small arm: `labdrive run spec/scenarios/s04-fling.json --arm harness/labdrive/Fixtures/StallWindow/arm.toml --lane agent --out <dir>`
  proves a change to the driver without a built arm.
- `Fixtures/A11yFixture` is built by `make a11y-fixture` (and `make labdrive`): `labdrive a11y --app harness/labdrive/Fixtures/A11yFixture.app` fails exactly A1, A6 and A11.
- Swift builds and tests run through `scripts/apple-slot` (`make labdrive-test`).
