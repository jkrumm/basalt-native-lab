# Basalt Lab measurement protocol

The rules every arm, driver and result obeys. A number that breaks a rule here is not reported. Decided 2026-12-21
(owner and planning session); change it only in its own commit with the reason, never inside an arm's change.

## 1. Arms and lanes

| Arm id | Platform | Stack |
|-|-|-|
| `rune-mac` | macOS | Rune (pinned dev rev, `arms/rune`) |
| `swift-mac` | macOS | SwiftUI + AppKit (`arms/swift`) |
| `tauri-cef` | macOS | Tauri 3, tauri-runtime-cef, React 19 + basalt-ui 3 (`arms/tauri`) |
| `tauri-wry` | macOS | Tauri 3, tauri-runtime-wry (WKWebView), the same frontend (`arms/tauri`) |
| `nsh-mac` | macOS | Native Shell 0.11.0, TSX over AppKit views (`arms/nsh`) |
| `rune-ios` | iPhone | Rune iOS (`arms/rune`) |
| `swift-ios` | iPhone | SwiftUI (`arms/swift`) |
| `expo-ios` | iPhone | Expo SDK 58 + Uniwind (`arms/expo`) |
| `nsh-ios` | iPhone | Native Shell 0.11.0, the same TSX over UIKit views (`arms/nsh`) |
| `nitro-ios` | iPhone | NitroUI 0.8.0, React and TypeScript on Hermes over UIKit views (`arms/nitro`) |

Each arm also has a `hello` twin (empty window or screen in the same shell): its numbers are the floor, and the Report
shows every runtime KPI raw and over the floor.

Lanes never mix in one column.

| Lane | Hardware | Who runs it |
|-|-|-|
| agent | the dev host: Mac mini M2 Pro, 32 GB, macOS 26.7, a dummy display adapter 1920x1080 @120 Hz at 1x scale | the factory (`make measure LANE=agent`) |
| owner | the owner's MacBook Pro M2 Max, 32 GB, built-in ProMotion panel, lid open, on power | the owner starts the runner, hands off |
| phone | iPhone 15 (60 Hz panel), driven from the dev host over devicectl and XCUITest | the factory (`make measure LANE=phone`) |

### KPI validity by lane

| KPI | agent lane | owner lane | phone lane |
|-|-|-|-|
| build clean and incremental, bundle size, LOC, testability, change cost | absolute | - | - |
| cold and warm start, time to interactive, memory at 10k, retained memory | regression guard only (1x framebuffers) | absolute | absolute |
| scroll p95 and hitch ratio, key-to-screen, idle CPU, Liquid Glass, blind rating | guard only, and only when the session check passes (window unoccluded at 120 Hz); else not run | absolute | absolute (60 Hz noted) |

The Report ranks arms only on absolute cells. The agent lane catches regressions between campaigns.

## 2. KPIs

These are the measured numbers; what else the Report judges, and on which evidence, is in `spec/evaluation.md`.

All times on one clock, `mach_continuous_time`, converted to ms. Every run writes one JSON line (section 7).

| KPI | Start -> end, unit | Instrument |
|-|-|-|
| Cold start | process exec (launcher stamp) -> first presented frame showing 20 thumbnails of the Photos grid; ms. Cold: process dead, app container data and thumbnail cache wiped, binary unchanged since a dropped first launch | launcher stamp + arm `ready` signpost; Mac: the frame confirmed by ScreenCaptureKit (labdrive); iPhone: XCTApplicationLaunchMetric cross-check |
| Warm start | the same with caches kept | the same |
| Time to interactive | cold start end -> the first scripted key or tap whose change is on screen; ms | labdrive / XCUITest |
| Idle CPU, idle memory | 60 s after Photos settles, window visible and frontmost: CPU-seconds / 60 over the arm's process family; footprint at the end; % of one core, MiB | external sampler (`proc_pid_rusage`, `footprint` phys_footprint), process family: CEF child tree, WKWebView WebContent and Networking processes by set difference |
| Memory at 10k | after the scripted pass over all 10,000 photos, 10 s settle: footprint sum and the peak; MiB | external sampler; iPhone: in-process `phys_footprint` reported by the port, valid only while the ballast control passes |
| Retained memory | scenario s07: footprint 10 s after leaving Photos for Board minus idle memory; MiB | external sampler |
| Scroll | per-frame present interval over the fixed 20 s scripted fling of s04: p95 in ms and hitch ratio (ms of hitch per s) | Mac: ScreenCaptureKit stream in labdrive, a repeated frame during scripted motion is a dropped frame (instrument A); xctrace Animation Hitches as a cross-check where its stall control passes. iPhone: xctrace Animation Hitches on device, else the in-app presented series (instrument B, never ranked in the same column as A) |
| Key-to-screen | driver event time (Mac: CGEventPost timestamp; iPhone: the synthesized touch time) -> first presented frame with the change; ms; 50 samples per run | Mac: ScreenCaptureKit region watch (instrument A); iPhone: arm `presented` signpost (instrument B). Photon time excluded |
| Bundle size | release .app du -k and zipped; iPhone: App Thinning size report for iPhone15,4; MiB | one script for all; CEF counted with its framework |
| Build | clean: empty target dir and DerivedData, warm package registry, sccache off -> runnable release binary; incremental: the fixed edit (a string in the Board column header) -> runnable debug binary; s | agent lane only, under the Apple slot, host load under 1 |
| LOC | `tokei` over `spec/loc.toml` (a glob map per arm and screen); generated code, tokens, the shared core and tests excluded | one tool |
| Hot reload | save of the fixed edit -> presented frame with the changed string; s; "none" where the stack has no reload (Rune iPhone today) | the arm's best loop an agent can use |
| Testability | 0-5, one point each: element tree dump without a display; JSON accessibility tree; screenshot without a GUI session; scripted input with an idle wait; the 12 scenarios pass on the agent lane | binary checks, `make arm-check ARM=<id>` |
| VoiceOver | 20 items (`spec/a11y.md`): 12 automatic from one walker (NSAccessibility on Mac, XCUITest on iPhone), 8 manual by the owner | walker + owner checklist |
| Change cost | the fixed change C1 (SPEC.md): files touched, lines changed, minutes from the lead's start to green | the change rows' records |
| Blind rating | owner rates shuffled same-screen pairs of the same scenario frame, 4 criteria (looks native, calm, dense enough, polish), 20 % repeated pairs as a consistency check | one capture per arm, random ids, the key kept on the dev host |

## 3. Comparability rules

- **One dataset.** `dataset/manifest.json` (Open Images V7, 10,000 CC BY 2.0 photos: id, url, sha256, bytes, author,
  licence). The files live outside git on each machine. Every result carries the manifest hash; the core refuses to run on a
  mismatch.
- **One core.** All arms of a campaign link the same core commit. `make report` fails when two arms of one campaign name
  different core commits, Rune revs or dataset hashes.
- **Pinned stacks.** Exact versions, no ranges: Rune by rev, Native Shell by release and archive sha256, Tauri and its runtimes by exact alpha, Expo SDK and every npm
  package exact, Xcode and Swift recorded. A bump is its own commit with the reason.
- **Idioms.** Each arm is written the way its stack documents. No hand-tuning beyond the stack's documented best practice
  (no manual DOM writes in React, no custom rasterizer in SwiftUI). Every arm virtualizes the Photos grid and declares it in
  `arms/<arm>/arm.toml` (`photos = "virtualized"`).
- **Parity.** `spec/PARITY.md` marks every SPEC item per arm: `done`, `own-drawn` (built without the system part),
  `not possible` (the stack cannot today, with the upstream issue), `blocked` (two attempts failed, upstream issue filed).
  A KPI of a scenario that touches a not-done item is reported with that mark.
- **Rounds interleave.** A campaign runs round 1 of every arm, then round 2, never all runs of one arm in a block.
- **Gates per run.** On AC power, Low Power Mode off, thermal state nominal, other processes under 5 % of one core over
  the 10 s before the run, except kernel_task and the host's named always-on services, which together stay under 150 % of
  one core and are recorded per run. A run that fails a gate is retried once, then counted as rejected; the Report lists
  rejected runs.
- **Repeats.** n = 20 cold and 20 warm launches (the first 2 of each dropped), 10 scroll runs, 10 key-to-screen runs of 50
  samples, 5 idle windows, 5 full passes for memory.
- **Statistics per run, never pooled frames.** Median, IQR and p95 over runs; a bootstrap 95 % confidence interval over
  runs. A comparison says "no call" when the intervals overlap or the gap is under 10 %.
- **Positive controls, per arm and lane, each campaign.** Stall: the core blocks the UI thread's next frame 40 ms every 60
  frames, and the instrument must count those hitches within 10 %. Ballast: the core allocates and touches 200 MB, and
  footprint must rise 200 MB +/- 10 %. Input delay: the port delays its reaction 50 ms, and key-to-screen must rise 50 ms
  +/- 5 ms. A failed control marks that KPI's cell "not comparable" for the arm.
- **Environment.** `env.json` per run: git sha, core sha, dataset hash, Rune rev, toolchain versions, hw.model, display
  mode and refresh rate, scale factor, power source, thermal state, load average, uptime.
- **Campaigns are frozen.** A campaign is a tag `campaign-<n>`; its results are the official ones. Anything later is a
  snapshot and is labelled so.

**Campaign 1 is the short finish (the owner, 2026-12-28).** There is no quiet window on the dev host. By decision, every
runtime cell of the agent and phone lanes and both build times (clean and incremental) are "not run". The drivers are
proven where they measure: the three positive controls of the owner lane on the MacBook, in the same night as its runs.
The Mac driver reads each arm's signposts from the file the arm writes them to (same names, same clock), so the night
needs no administrator right. `nitro-ios` joined on 2026-12-29: its screens are built after the tag, it has no automated
phone lane and no second change (C2), and it is judged by the owner's iPhone session, C1, size, possibilities, upkeep and
faults. No KPI definition and no limit of section 6 changes.

## 4. Drivers and the port

- **macOS:** `harness/labdrive`, a Swift CLI. It reads `spec/scenarios/*.json`, launches the arm, posts CGEvent wheel,
  key, mouse and drag events by window coordinates, and watches the window through a ScreenCaptureKit stream for frame
  timing. It needs Accessibility and Screen Recording permission once per machine. Arm-blind: it works the same on a
  Metal layer, a WKWebView and CEF.
- **iPhone:** `harness/ios-runner`, one XCUITest bundle that drives any arm through
  `XCUIApplication(bundleIdentifier:)` with coordinate gestures from the same scenario files; results are copied out of
  the app containers with devicectl.
- **The port** (what an arm adds, nothing more): launch arguments `--lab-reset` (wipe app data and thumbnail cache),
  `--lab-goto <screen>`, `--lab-control <stall|ballast|input-delay>`; the signposts `lab.ready` (first frame of a
  screen with its content) and `lab.presented` (frame containing the reaction to the last input) in subsystem
  `com.jkrumm.basaltlab`; on Mac a menu item Lab > Run measurement that starts the owner-lane runner on this arm.
- Rune's virtual clock and headless runs serve its own tests and screenshots, never a measured number.

## 5. Delivery

- Every master build of a Mac arm that changed is Developer ID signed on the dev host and pushed to the MacBook
  (`~/Applications/Basalt Lab/`) by `make deploy`; it arrives without a quarantine flag. Notarization runs only for a
  campaign tag. No arm carries an in-app updater: it would sit in the binary whose size, start and memory are measured.
- Every changed iPhone arm is installed on the paired iPhone by devicectl in `make deploy` (development signing).
- The owner lane measures the notarized campaign build; the agent lane measures ad-hoc builds of the same commit.

## 6. How the Report decides

Written before any campaign data exists. The Report recommends; the owner decides, one call for desktop and one for
mobile.

**Speed first, against felt limits.** Each cell below is judged on the 95 % confidence interval of its median over runs
(section 3), on absolute cells only (owner and phone lanes). It passes or fails only when the whole interval lies on one
side of the limit; else it reads "borderline" and decides nothing. For an iPhone gap row the limit is the best arm's
median plus 100 ms. Two arms that both pass are not told apart by that KPI: the difference is shown and does not decide.
A p95 over the limit is written beside a passing median. A marked, rejected or missing cell is neither. Snapshots of
2026-12-26 existed when these limits were written, and no limit was taken from them.

| KPI | Passes when | Source of the limit |
|-|-|-|
| cold start | 1000 ms or less | Nielsen: up to 1 s the flow of thought is kept ([response times](https://www.nngroup.com/articles/response-times-3-important-limits/)) |
| warm start | 400 ms or less | Apple's launch goal for the first frame, 400 ms ([WWDC19 session 423](https://developer.apple.com/videos/play/wwdc2019/423/)); held against the first frame with thumbnails |
| time to interactive, Mac | 250 ms or less | Apple's tools report a hang from 250 ms ([hangs](https://developer.apple.com/documentation/xcode/understanding-hangs-in-your-app)) |
| key-to-screen, Mac | 100 ms or less | under 100 ms a delay is rarely noticeable (the same page; Nielsen's 0.1 s) |
| time to interactive and key-to-screen, iPhone | 100 ms or less above the best arm | the phone figures hold the driver's own delay, so only the gap is judged; 0.1 s as above |
| hitch ratio | 10 ms/s or less | Apple rates this "good" ([hitches](https://developer.apple.com/documentation/xcode/understanding-hitches-in-your-app)) |
| scroll p95 frame interval | 16.8 ms or less | the lab's choice: 95 % of frames at 60 a second or better, on a 120 Hz panel too |
| idle CPU | 1 % of one core or less | the lab's choice; no platform figure |
| idle memory | Mac 400 MiB, iPhone 250 MiB or less | the lab's choice; Apple states no figure ([memory](https://developer.apple.com/documentation/xcode/reducing-your-app-s-memory-use)) |
| memory at 10k | Mac 1024 MiB, iPhone 600 MiB or less | the same |
| retained memory | 100 MiB or less | the same |

**Then the whole picture.** The Report shows all ten dimensions of `spec/evaluation.md` per stack, each with its verdict,
evidence and grades, and says for each of the owner's kinds of app which dimensions weigh most (the table there). The
blind rating sits in its user experience dimension; bundle size, LOC, build time, testability and change cost sit in the
dimensions that cite them. No composite score. Every "no call" is said as such. The owner's points from his session notes
are listed numbered in his words with what happened to each.

## 7. Results

`results/<campaign>/<lane>/<arm>/<kpi>.jsonl` (one line per run: kpi, value, unit, n, the run's samples, env reference)
and `results/<campaign>/env/*.json`, committed gzip-compressed. `results/<campaign>/summary.json` is generated by
`make report-data` and is the only input of the Report.
