# Session spike: what the dev host's GUI session can run

Row `nl-spike-session`, 2026-12-21. Question: can the agent lane run scroll and key-to-screen (PROTOCOL.md section 1: "only when
the session check passes"), and what does that check consist of? Observed only: the probe never changes the display's lock or sleep state. It does hold one activity assertion while it runs (App Nap off, which also defers idle system sleep): the dev host does not idle-sleep, and a sleeping host would not run the lane anyway.

## Verdict

The earlier records (console locked, black capture, no injected input) do not hold today on this host. The session was never locked and stayed on the
console for all 3,596 sampled seconds of both runs, the window was visible in every one, and the display link ran at a median of 120 Hz.
Input and capture work from the signed bundle once Accessibility and Screen Recording are granted to it. Two things stay open:
the bare executable posts no input (its grant belongs to the terminal's responsible process, not to the binary), and the hitch counter
passes its stall control only while the host is quiet.

| Probe | Bundle (run 1) | Bare executable (run 2) |
|-|-|-|
| lock flag, occlusion | not locked, visible 1798 of 1798 s | the same |
| display-link rate | median 120.0 Hz; 3 s under 110 Hz; one 18 Hz second | median 119.9 Hz; 80 s under 110 Hz (min 89) |
| 100 CGEventPost events | 100/100 (50 key, 50 click) | 0/100 |
| ScreenCaptureKit, 20 s | 2359 frames, 2356 distinct, 0 blank | 2029 frames, 1968 distinct, 0 blank |
| Animation Hitches vs 40 ms stalls | 70 counted for 47 stalls, 44 stalls matched, 26 extra: control fails | 55 counted for 54 stalls, 52 matched, 3 extra: control passes |

## What each probe is

The probe is `spikes/session`: an AppKit window (640x360) with a bar moving on a display link and a frame counter, so every frame differs.
One flag per probe; the per-second log line (lock flag, occlusion, display-link callbacks a second) is always on.

| Flag | Probe |
|-|-|
| (always) | `CGSessionCopyCurrentDictionary` lock and console flags, `NSWindow.occlusionState`, `CADisplayLink` callbacks a second. The first 2 s are not sampled |
| `--events` | 50 key and 50 click `CGEventPost` events 40 ms apart on the HID tap; the window counts the `keyDown` and `mouseDown` it receives |
| `--capture` | a ScreenCaptureKit stream of the window for 20 s: frames, distinct frames (hash of the pixels), single-colour frames |
| `--stall` | a 40 ms block of the main thread before the frame's update, every 60 frames, for 30 s; each stall is logged with `mach_continuous_time` |

`scripts/session-run.sh` runs one observation run (events at 5 s, capture at 12 s) and one hitches run: `xctrace record --template 'Animation Hitches'`
over a probe with `--stall`. `scripts/session-hitches.py` exports the `hitches` table and the trace's `time-info`, puts the logged stalls on the trace
clock, and counts hitch events of 25 ms or more (3 frames at 120 Hz; a 40 ms stall costs 4) inside the stall window. Rows of 8 ms are one-frame jitter and
are not counted. The row's own count rule is "within 10 % of the logged stalls", so noise hitches count against the instrument: a loaded host fails the control.

The first version updated the frame, then stalled, with an explicit `CATransaction` that commits at once: xctrace then showed one-frame hitches at
unrelated offsets (12 of 54 stalls matched). Now the stall goes first and the update rides the implicit transaction, which commits after it; every stall shows as a 33 to 42 ms hitch about 25 ms after it begins.

## Runs

Run 1 is the signed bundle `com.jkrumm.basaltlab.session-probe` (Apple Development, identifier-only designated requirement, started with `open`), 30 min.
Run 2 is the bare executable with the same signature, started in a fresh `hc` terminal, 30 min. Raw logs: `docs/spikes/session/*.log.gz`.

### Run 1: bundle

```
locked=no locked_s=0 of=1798 onconsole_s=1798
occlusion=visible visible_s=1798 of=1798
displaylink_hz=120.0 min=18.0 p5=117.0
events=100/100 key=50/50 click=50/50 tap=hid posted=100 ax_trusted=true post_event=true
capture=ok frames=2359 distinct=2356 nonblank_distinct=2356 blank=0 secs=21
hitches=70/47 stalls_logged=47 hitches_counted=70 matched=44 extra=26 min_ms=25
```

### Run 2: bare executable

```
locked=no locked_s=0 of=1798 onconsole_s=1798
occlusion=visible visible_s=1798 of=1798
displaylink_hz=119.9 min=89.1 p5=110.8
events=0/100 key=0/50 click=0/50 tap=hid posted=100 ax_trusted=false post_event=false
capture=ok frames=2029 distinct=1968 nonblank_distinct=1968 blank=0 secs=20
hitches=55/54 stalls_logged=54 hitches_counted=55 matched=52 extra=3 min_ms=25
```

## Result table

| Result (row's table) | Came true |
|-|-|
| all five pass | Bundle: occlusion, rate, events and capture pass; hitches fail on this host while other leads build (the load average read 49 right after run 1) and pass at 55/53 (a short run) and 55/54 (run 2). The gate is real but the host must be quiet, the same gate PROTOCOL.md section 3 already puts on every run (other processes under 5 % of one core) |
| events 0/100 | Bare executable only. The bundle posts 100/100 |
| capture blank | No. Both runs capture distinct, non-blank frames. The bare executable's capture works with no grant given to that binary |
| occluded or locked | No, in 3,596 sampled seconds |
| stall control fails | On a loaded host, yes: extra hitches of 25 ms or more appear that no stall explains. `make session-check` reports it as a failed gate, and the sampler must run it on a quiet host |
| grant works only for the .app | Yes for input: Accessibility and the post-event right are held by the bundle, not by the bare executable in a terminal. Screen Recording reached both |

## What the later rows do

- `nl-harness-labdrive` ships as a signed bundle; its Accessibility and Screen Recording grant is made once, on the bundle at its stable path.
  A bare executable in an `hc` terminal gets capture but no input.
- `nl-harness-sampler` gates agent-lane scroll and key-to-screen on `make session-check` and on the load rule; with the gate red the lane keeps
  build, size, LOC and testability. The check runs about 2 min.
- Agent-lane scroll stays a guard, never ranked (PROTOCOL.md section 1); the stall control decides per run whether xctrace's hitch count is usable.

## The gate

`make session-check` (or `scripts/session-check.sh [bundle|bare]`) runs the probe 40 s plus the hitches run and exits 0 exactly when:

| Check | Pass |
|-|-|
| occlusion | `visible` in every sampled second |
| displaylink_hz | median of the per-second rates is 110 or more |
| events | `100/100` |
| capture | `ok`, `blank=0` and `nonblank_distinct` of 10 or more |
| hitches | counted hitch events within 10 % of the logged stalls |

The count takes every hitch of 25 ms or more in the stall window, so a loaded host adds hitches of its own and the line is red.
It stays red: PROTOCOL.md section 3 asks the instrument for the forced count within 10 %. A `why` line under it says which case
it is (`matched`, `extra` and the load): host noise (rerun on a quiet host), stalls the count missed, no stall logged, or no readable recording.
A recording in which xctrace crashes, or that leaves no readable trace, is made once more.

The lock flag is printed, not gated: it matters through the checks it spoils. `make session-build` builds the probe under the Apple slot, signs it with the
Apple Development identity, and installs the bundle and the bare executable at `~/.local/share/basalt-native-lab/` so a grant survives a rebuild.
`make doctor` runs `scripts/doctor.d/session.sh`, a 4 s report that never fails the doctor.

## Other findings

- `make session-check` after the runs: the bundle passes all five (hitches 55/55, host quieter); `make session-check MODE=bare` fails on events 0/100 and passes the other four (the script exits 1 for a failed check and 2 when the probe run itself fails; make reports either as its error 2).

- `open -n -W` starts an app in another working directory: every path handed to it must be absolute.
- Building the probe waited 4 to 45 min for the exclusive Apple slot on a busy host; the build itself takes 12 s.
