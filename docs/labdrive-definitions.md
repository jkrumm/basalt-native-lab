# labdrive: fixed definitions

Read before a change to the timing, the gates or the stall control of `harness/labdrive/`. Moved from `harness/labdrive/AGENTS.md` unchanged.

## Definitions the protocol leaves open

- **Start:** the stamp before `posix_spawn` to the first display refresh at or after `lab.ready`. The refresh counts whether or not it changed the picture: an arm may
  post after its frame is up. A blank window fails the run. `reset` is `--lab-reset` on the timed launch, so every arm's cold start holds the same wipe.
- **A start on Photos** ends on the first refresh from that one on whose `photos.grid` shows thumbnails (PROTOCOL.md section 2): `lab.ready` says the frame has gone out, and on every Mac arm but Rune the display was
  up to some 40 ms behind it (2026-12-29). Shown is 50 % of the grid's sampled pixels off its most common colour (`Frames.gridShown`): 20 of 35 cells or more, while blank cells and placeholders read 6 % at
  most. None in 3 s fails the run. Time to interactive starts from this refresh too (the cold start end, PROTOCOL.md section 2), so it reads shorter than before by that lag. A hello twin and the other screens keep the `lab.ready` refresh. The iPhone runner takes the signpost alone.
- **Before a click** the window has to be still for 50 ms (2 s at most, then it goes ahead): an opening animation is no reaction.
- **Interval:** from one changed frame of the watched region to the next. A freeze that lasts to the end of the motion counts as an interval.
- **Hitch count:** intervals over 29 ms, between 3 and 4 refreshes at 120 Hz so that jitter never decides one. **Hitch ratio:** the time beyond one refresh of every interval over 1.5 refreshes, per second of motion.
- **Wheel:** 240 events a second, never under the floor speed, so a fluid arm has a new picture for every refresh.
- **Stall control:** forced stalls = the arm's `lab.stall` signposts inside the scroll window, never derived from captured frames (the capture misses some). An arm that posts none is not judged.
- **Doubled intervals** (over 1.5 refreshes, up to 29 ms; `selftest` prints them) are not the wheel's doing: seen 2026-12-22/23 on a loaded host, 2.5 to
  3.5 % with and without a wheel, and the 240 Hz wheel gave StallWindow movement at each display-link tick. Most were ticks that did not fire. A hitch gate read on a loaded host proves nothing.
- **Time to interactive** holds the driver's own reaction, the same for every arm: the wake-up after `lab.ready` and the pointer's move.
- **Session check:** once a series (one `campaign`), before the first run that needs it, and once more if it fails. A green verdict holds for the series, a red one for its round. The other gates run before every run.
- **A cell with no accepted run** is "not run" with the last reason. A run that fails twice, by a gate or on its own, is recorded as rejected.
- **Extra rounds:** after the last round a lane plays the runs its cells are short of, still one of every arm at a time, and the controls without a verdict,
  at most twice. A cell or control still missing then ends the lane with exit 4, as does an arm that cannot run at all. A scenario whose target the arm file
  does not place is "not run" and short of nothing: the arm says it cannot play it, and no repeat would.
- **Ten rejected runs in a row** stop a lane (exit 1, naming the last reason). A `--resume` lane runs unattended: it counts them per arm, cuts that arm out until the
  next extra round, and stops only when no arm is left. A red session check tries no run and counts none.
- **A snapshot** (a tag that is not `campaign-<n>`) keeps a run whose gate failed and writes the gate on its lines (`gate_failed`). The console preflight
  still applies. A `campaign-<n>` tag rejects such a run.
- **The ballast control** is its own short journey (Photos, 10 s), with and without the ballast.

