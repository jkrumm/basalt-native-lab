# Evaluation: ten dimensions

What the Report says about a stack beyond its numbers. The questions, the evidence and the rule for each verdict are
written here before anyone answers one. `docs/PROTOCOL.md` still rules every measured number, and `docs/SPEC.md` every
item an arm builds: this file adds neither.

## How to answer

- **Per stack.** Rune, SwiftUI + AppKit, Tauri 3, Native Shell, Expo. Tauri CEF and wry get separate answers where
  they differ, and so do Mac and iPhone.
- **Every answer carries one grade.** A claim without a grade is not allowed.

| Grade | Means | Must name |
|-|-|-|
| lab | seen in the lab | the Issue, commit, record or file that shows it |
| probe | tried in a probe outside an arm | the probe's code or log, and the pinned version |
| docs | read in documentation or source, not run | the page or the file at the pinned version, and the date read |

- **"Not known" is an answer.** It says what would settle it.
- **A number is quoted with its lane, campaign and host.** A figure from a loaded host or a single run says so.
- **Pins.** An answer holds for the pinned version of the campaign. A bump reopens the answers it touches.

## Verdicts

Each dimension gets **strong**, **usable** or **weak** per stack, by the rule under its table. Three rules hold for all:

- "Strong" needs grade lab or probe on every item that can be run. A fact about a project (age, releases, licence,
  who stands behind it) is read and counts. Otherwise documentation alone reaches "usable" at most.
- A dimension with a "not known" item cannot be "strong".
- Where an answer meets both "weak" and another verdict, it is "weak". One that meets neither "strong" nor "weak" is
  "usable".

There is no composite score and no ranking across dimensions.

## 1. Rendering and design reach

**Question:** can the stack draw what a design asks for, and does the result look like the platform?

| Item | To answer | Evidence |
|-|-|-|
| RD1 | Which SPEC items are `done`, `own-drawn`, `blocked` or `not possible`, per platform? | `spec/PARITY.md`, counted per mark |
| RD2 | Does it give system materials (Liquid Glass) on navigation and floating controls? | the arm's view walk or a screen capture of the window |
| RD3 | Can it draw something no component offers: a custom shape, a shader or canvas, a custom layout? | a probe that draws one and its code |
| RD4 | Do shared-element transitions and springs run at the display rate, interruptible? | SH6 and SH7 in the built arm, a capture mid-flight and reversed |
| RD5 | Do text, emoji, right-to-left and IME text render and select as on the platform? | a probe with one fixed string of each, captured |
| RD6 | How far do the basalt tokens reach (four sets, accent, density) before a system control ignores them? | T1 to T6 notes in `spec/PARITY.md`, the token mapping file |

**Strong:** no SPEC look item `blocked` or `not possible`, real system materials, custom drawing shown.
**Weak:** a navigation or material item `not possible`, or custom drawing needs a second technology.

## 2. System APIs and platform reach

**Question:** when the app needs the system, how far is it?

| Item | To answer | Evidence |
|-|-|-|
| SA1 | Menus, menu bar extra, context menus, keyboard shortcuts: system or drawn? | `spec/PARITY.md` SH3, SH4, B5 |
| SA2 | Notifications, share sheet, file open and save, drag from and to other apps: built in, a plugin or own binding? | a probe per API, or the documented API at the pin |
| SA3 | Photos library, camera, keychain, background work, widgets or app intents: which are reachable? | the documented API or plugin at the pin, a probe for any claimed own binding |
| SA4 | What does binding a missing system API cost: languages touched, lines, a rebuild of what? | a probe that binds one API, its diff and times |
| SA5 | Which targets does one code base reach today, and which with platform code? | the arms built, `spec/loc.toml` counts of platform-only files |
| SA6 | Are entitlements, App Groups and privacy strings set in the project the stack generates, without hand edits after generation? | the arm's build scripts and config |

**Strong:** every API of SA1 and SA2 built in or a maintained first-party plugin, and SA4 under 50 lines in one place.
**Weak:** one of SA2 has no way at all, or a binding means forking the stack.

## 3. The agent's loop

**Question:** how well can an agent write, build, see, find the fault and prove the fix, without a human?

| Item | To answer | Evidence |
|-|-|-|
| AL1 | How long from a saved edit to the changed behaviour, warm and cold? | `make kpi-build` and `hot_reload` in `arm.toml` |
| AL2 | How does the agent see the result: tree dump, headless snapshot, window, simulator, phone? | `make arm-check`, the commands in `arm.toml` `[testability]` |
| AL3 | Which steps need a window, a simulator, a phone, a signing identity or a human? One row per step | the arm's make targets and `AGENTS.md`, the Errands raised for it |
| AL4 | When it fails, does the message name the file, the line and the cause? | five fixed faults planted (type error, missing token, crash in a handler, broken layout, failing core call), each message kept |
| AL5 | Does the agent's knowledge fit the pinned version, or must it read the source first? | the arm's `AGENTS.md`, wrong API guesses counted in C2 |
| AL6 | How did C1 and C2 go? | `results/change/`, `results/change-c2/` |

**Strong:** warm loop under 30 s, the screen seen headless, no human and no phone for C2's Mac side, all five faults
named.
**Weak:** seeing a change needs a human or an unlocked console, or a warm loop over 5 minutes.

## 4. Self-verification and testability

**Question:** can the stack's own tools prove that the app does what the spec says?

| Item | To answer | Evidence |
|-|-|-|
| TV1 | Testability score 0 to 5 | `make arm-check ARM=<id>` |
| TV2 | Can a UI test run without a display, and does it run the real view code or a mock of the platform? | the arm's headless tests and what they replace |
| TV3 | Which of the 12 scenarios and 20 accessibility items can be judged by machine? | campaign records, `spec/a11y.md` results |
| TV4 | Of the faults fixed after an arm's screens were first green, which could no test have caught? | the arm's `fix` commits, each with whether a headless test reaches it |
| TV5 | Do tests give the same answer twice? | 20 runs of the arm's suite on an unloaded host, failures counted |

**Strong:** testability 5, headless tests on the real view code, no flaky run in 20.
**Weak:** testability 2 or less, or the screen can only be checked by eye.

## 5. CI and delivery

**Question:** what does it take to check, build, sign and ship every change?

| Item | To answer | Evidence |
|-|-|-|
| CI1 | Minutes of a CI run, cold and with a warm cache | the arm's workflow runs, median of the last 10 |
| CI2 | How often does a run fail for a reason outside the change? | the same runs, each red one classed by its log |
| CI3 | What runs on Linux, what needs a Mac, what needs the dev host? | `.github/workflows/`, `project.yaml` steps |
| CI4 | What does signing, notarizing and installing need, and can a script do all of it? | `docs/delivery.md`, the arm's release and device targets |
| CI5 | Cache size and toolchain downloads a fresh machine needs | the CI cache list, the arm's setup script |
| CI6 | Can a fix reach users without a store review or a new install (over-the-air update)? | the documented mechanism at the pin |

**Strong:** checks run on Linux, a cached Mac run under 15 minutes, under 1 in 20 runs red for outside reasons,
delivery fully scripted.
**Weak:** a cold run over 45 minutes with no working cache, or delivery needs a person at a screen.

## 6. Errors and stability

**Question:** what does a fault look like, and does the app survive it?

Each arm gets the same faults: the core returns an error on a board write, a thumbnail file is corrupt, the dataset
directory is missing, a handler throws or panics, a background task never returns.

| Item | To answer | Evidence |
|-|-|-|
| ES1 | For each fault: visible to the user, only in a log, or silent? | the fault injected in the built arm, screen and log kept |
| ES2 | For each fault: does the app keep running, lose the screen or exit? | the same runs |
| ES3 | Does the type system force a caller to handle a core error? | the binding's signature and one call site |
| ES4 | What reaches a crash report or log in a release build: symbols, file and line? | a forced crash of the release build, the report kept |
| ES5 | Crashes, hangs and leaks seen during the lab | Issues, campaign records, retained memory |

**Strong:** no fault silent, none ends the app, a release crash names file and line.
**Weak:** a fault ends the app where the stack gives no way to contain it, or a release build drops errors silently.

## 7. Code patterns and maintainability

**Question:** does the obvious way to write it stay readable as the app grows?

| Item | To answer | Evidence |
|-|-|-|
| CM1 | Lines per screen and in total, and lines in a second language or build scripts | `make kpi-loc`, `tokei` on the arm's scripts |
| CM2 | Is there one documented way for state, async work, navigation and lists? | the stack's guide at the pin, the arm's code |
| CM3 | Workarounds: how many places fight the framework, and why? | a list from the arm's code comments and `AGENTS.md` rules |
| CM4 | What do compiler, linter and formatter catch without extra setup? | the arm's lint target, the five faults of AL4 |
| CM5 | How did C2's refactoring go: files touched, behaviour broken? | the C2 record |
| CM6 | Would a developer new to the stack find a feature's code from its screen name? | a fresh reviewer asked to locate three behaviours, hits and time noted |

**Strong:** one documented way, fewer than five workarounds, the C2 refactoring without a fault.
**Weak:** workarounds in most screens, or the refactoring broke behaviour the tests did not see.

## 8. Upkeep and risk

**Question:** what does it cost to stay on this stack for three years, and who could drop it?

| Item | To answer | Evidence |
|-|-|-|
| UR1 | Stable version, pre-release or a pinned revision? Age of the project | the pin, the repository's release list |
| UR2 | Releases and breaking changes in the last 12 months, or since the first commit | the changelog, breaking entries counted |
| UR3 | Who stands behind it: company, foundation or one person, and licence | the repository, the licence file |
| UR4 | Upstream response: open issues, median time to a first answer on the issues the lab hit | the issue links in `spec/PARITY.md` and `docs/spikes/`, read on a named date |
| UR5 | Direct and transitive dependencies, and advisories open against them | lock files, an audit tool |
| UR6 | One trial bump of the pins: minutes and lines to green | a bump on a branch, its record |
| UR7 | If it were dropped, what survives: the core, the UI code, neither? | `spec/loc.toml` split of shared and stack-bound code |

**Strong:** stable releases, a funded owner or the platform vendor, a trial bump green in under an hour.
**Weak:** pre-release or revision pin and one owner, or a bump needs a rewrite of a screen.

## 9. User experience

**Question:** would the person using it know it is not a system app, and does it serve every way of using it?

| Item | To answer | Evidence |
|-|-|-|
| UX1 | The blind rating, four criteria | the campaign's `rating/ratings.json` |
| UX2 | VoiceOver: automatic and manual items passed | `spec/a11y.md` results |
| UX3 | Keyboard, pointer, trackpad gestures, touch: which work as on the platform? | SH4, P2, P4, P5, B2, M8 tried in the built arm |
| UX4 | Platform habits: undo, find, text selection, drag, sheets, back gestures, window restore, Dynamic Type, Reduce Motion | a checklist walk per platform, each habit yes or no |
| UX5 | What did the owner say after using it? | his notes, quoted with the date |

**Strong:** rated level with SwiftUI or better on "looks native", at least 17 of 20 accessibility items, no habit of
UX4 missing that a stack setting cannot restore.
**Weak:** pairs lost on "looks native" in most frames, or fewer than 12 accessibility items.

## 10. Speed and resources

**Question:** is it ever felt to be slow or heavy?

| Item | To answer | Evidence |
|-|-|-|
| SR1 | Which felt limits of PROTOCOL.md section 6 does it pass? | `results/<campaign>/summary.json`, owner and phone lanes |
| SR2 | Where it fails one: is the cause the stack or the arm's code? | a profile of the failing scenario |
| SR3 | Memory and size over the hello twin: what the app costs, what the stack costs | `summary.json` `over_twin` |
| SR4 | Idle and background behaviour: timers, wakeups, processes | the sampler's process family over scenario s03 |

**Strong:** every felt limit passed. **Weak:** a start, key-to-screen or scroll limit failed with the stack as the
cause. **Usable:** anything else.

## C2: the second change

Larger than C1 (SPEC.md) and the same for every stack. It is not part of the fixed spec and moves no campaign number.

### Before any arm starts

One commit on `core/`, not counted for any arm: cards get an optional `due` date (a calendar day, no time), with
`set_card_due` in undo and redo, exported through `core/ffi`. Seeding gives every fifth card a due date from 7 days
before to 13 days after the seed day, in a fixed order. An arm starts only when its Board and shell items are built.

### The task, given verbatim

> Add due dates to Basalt Lab in this arm, on every platform the arm ships.
>
> 1. **Field.** A card with a due date shows it as a badge (day and short month); a date before today uses the danger
>    colour role. The date is set, changed and cleared from the card with the platform's date control. It persists
>    through the core and undo and redo cover it.
> 2. **Screen.** A fifth screen, "Due", in the sidebar or tab bar (Mac: menu item, Cmd-5; launch argument
>    `--lab-goto due`). It lists every card with a due date under "Overdue", "Today", "Next 7 days" and "Later", ordered
>    by date, then title. An empty group is left out; with no dated card it says so. Choosing a row opens the Board with
>    that card selected and in view.
> 3. **System API.** A card due today or later has one pending local notification at 09:00 of that day, if that time is
>    still ahead. Changing or clearing the date, deleting or duplicating the card, undo and redo keep the pending
>    notifications right. Permission is asked when the first date is set, and a refusal leaves the rest working. Choosing
>    a notification opens "Due". After each change the app logs `lab.due-pending <count>`, the count read back from the
>    system's pending list.
> 4. **Refactoring.** Every card action (move, rename, duplicate, delete, set estimate, set due, sort) is declared once,
>    with id, title and when it is allowed. Context menu, Mac menu bar, palette or search sheet and shortcuts read that
>    declaration. Behaviour stays; existing test assertions are not edited.
>
> Add tests for the grouping (the boundaries included), for which notifications are pending, and that every action is
> offered where the list above says. Done means the arm's own check is green. A part the stack cannot do after two
> attempts is written down with the reason and left out.

### How it is run

- A fresh lead with no earlier session in this arm: it gets the task above, the arm's directory and the repository.
- The same model, effort and seat for every stack, recorded. One arm at a time; host load recorded.
- The lead writes down, as it happens, each look and each call for a human.
- Afterwards a second fresh agent, the same brief for every arm, walks the four numbered parts on the built app and reads
  the diff. The lead's session never judges itself.

### What is recorded

One file per arm, `results/change-c2/<arm>.json`.

| Field | Counted as |
|-|-|
| `minutes_to_green` | from the lead's first command to the first green check with the part complete, per platform |
| `red_runs` | check or build runs that exited non-zero |
| `faults_after` | faults the second agent found: breaking a numbered part, and other; later fix commits are listed |
| `screen_looks` | times the lead had to look at pixels: screenshot, window, simulator, phone |
| `tree_looks` | times a headless tree or log answered instead |
| `human` | times a human had to act, each with what for |
| `files`, `lines` | as `spec/change.md` counts them for C1 |
| `left_out` | parts not done, with the reason |
| `run` | model, effort, base and head commit, host load |

## What weighs for which app

The Report shows all ten dimensions per stack with their evidence. For each kind of app it reads the heavy ones first.
A "weak" there counts against the stack for that kind and is said in words; the others still appear.

| Kind of app | Weighs most | Why |
|-|-|-|
| Mac app | 2 system APIs, 3 agent's loop, 7 maintainability, 9 user experience | long-lived, many system touch points, built mostly by agents |
| iPhone app | 9 user experience, 2 system APIs, 5 CI and delivery, 10 speed and resources | touch habits are unforgiving, every release goes through signing |
| Small menu bar tool | 3 agent's loop, 10 speed and resources, 8 upkeep and risk | built in an hour, runs all day, rarely revisited |
| Photo app | 1 rendering, 10 speed and resources, 9 user experience, 2 system APIs | large grids, zoom, memory, the photo library |
