# The arm file, as the harness reads it

An arm is `arms/<dir>/arm*.toml` or `arms/<dir>/<sub>/arm*.toml`. `labdrive` (Mac) and the iPhone runner drive every arm with the
same `spec/scenarios/*.json`; what differs between arms, the place of a control in the window, stands here. The arm conforms to
the scenario, never the reverse. `labdrive` reads the keys below and ignores the others, which `arms/README.md` describes.

| Key | Meaning |
|-|-|
| `id` | the arm id of PROTOCOL.md section 1 |
| `platform` | `macos` or `ios` |
| `hello_of` | only in a hello twin's file (`arm-hello.toml`, `arm-ios-hello.toml`): its arm. It places no target, both drivers play each scenario up to the first step that needs one, and `make campaign` scores no testability for it |
| `bundle_id` | the app's bundle id; an open instance is quit before each launch |
| `app` | the built app the harness starts, relative to the repo root. Without it, `app_path` (what delivery reads) |
| `text_return` | iPhone only: `true` plays a bare `return` key as a typed newline, as the software keyboard sends it, for an arm whose fields do not submit on the driver's hardware Return |
| `family` | which processes count as the arm: `single` (the pid), `cef` (the pid and its descendants), `wry` (the pid and new WebKit helpers). Required to be measured: a wrong family is a wrong memory figure, so without it every cell of the arm is "not run" |
| `hot_reload` | top level, for `make report-data`: `"none"` where the stack has no hot reload, else the seconds from save to screen, measured by hand (`1.4`). Without it the cell is "pending"; any other value makes `make report-data` refuse the campaign, so `scripts/kpi.test.sh` fails on it |
| `[targets]` | where the named targets are (below) |
| `[testability]` | commands of the testability check, name = command (below); a command not declared scores 0 |
| `[kpi_build]` | what `scripts/kpi-build.sh` builds (below); without it the two build KPIs are "not run" |

The file is plain TOML without dates, multi-line strings and arrays of tables.

```toml
family = "cef"

[targets]
photos.grid = [0.20, 0.10, 0.80, 0.90]   # x, y, width, height
photos.cell = [0.26, 0.18]               # x, y

[testability]
tree = "make -s swift-tree"
```

## Testability and build

`make arm-check ARM=<id>` runs each `[testability]` command from the repo root with 60 s, one point each, plus one point when
s01 to s12 pass under `labdrive run` on the agent lane (an iPhone arm has none: 0). An arm declares what its own stack can do
with no display; a harness file of the arm's own is allowed, the app is not changed for it.

`prepare` builds what the commands run; it has no time limit and is no point.

| Command | Must |
|-|-|
| `tree` | dump the element tree without a display: exit 0 and print it |
| `a11y_json` | print the accessibility tree as JSON |
| `screenshot` | write a PNG to `$LAB_SHOT` without a GUI session |
| `input` | play scripted input, wait for idle, exit 0 |

`[kpi_build]` sits beside the top-level `build` (the release build) and needs all of: `clean_dirs` (paths inside the repo,
removed before the clean build), `debug_build` (command), `edit_file`, `edit_from`, `edit_to` (the Board column header string).
A Mac arm's two builds are its own platform's release and debug build; an iPhone arm's are unsigned builds for a generic
device, so no phone is needed (a Debug Expo build bundles its JavaScript, else the edit is not in it). `kpi-build` turns off
sccache and the cargo target seed and gives cargo a job per core; `FFI_TARGETS` in a command builds only that platform's
slice of the core. `make kpi-size` of an iPhone arm exports the built device app with App Thinning for iPhone15,4 (the team's
key, the Apple slot). The seed clone a dry run shows is not scanned for a clamp: it does nothing there. The measured build runs at the default priority: `kpi-build` refuses (exit 2) a build whose command, the recipe `make` runs for it, or a script either names under `scripts/` (its own text, not the scripts it calls) clamps the process with `taskpolicy -b` or `taskpolicy -c background|utility|maintenance`.

## Targets

A target is a fraction of the window, title bar included, origin top left: `[x, y]` is a point, `[x, y, width, height]` a rectangle,
whose centre takes the input. Where a scenario watches a target for a change, a rectangle is the watched region and a point
watches the whole window. Give rectangles where the table says so. Every Mac arm opens its window at 1280 x 800 points, inside the
main display; the window size is in each run's file.

| Target | What is there |
|-|-|
| `nav.photos` | the sidebar or tab bar item of Photos |
| `nav.board` | the item of Board |
| `nav.reader` | the item of Reader |
| `nav.theme` | the item of Theme |
| `photos.grid` | rectangle: the grid's visible part |
| `photos.cell` | a thumbnail in the first row. A click changes something on screen; a double click opens the viewer |
| `viewer.image` | rectangle: the photo in the viewer. A double click toggles fit and 1:1 |
| `viewer.filmstrip.start` | a thumbnail of the filmstrip, left of `end`; on a Mac arm the drag between them scrubs 14 photos (spec/comparability.md) |
| `viewer.filmstrip.end` | the filmstrip near its right edge: a drag from end to start scrubs to later photos |
| `board.card` | rectangle: the first card of the first column. A double click on its centre edits the title |
| `board.column2` | rectangle: the visible card area of the second column |
| `reader.body` | rectangle: the text |
| `reader.paragraph.start` | with the Reader scrolled to its end, the first word of a visible paragraph |
| `reader.paragraph.end` | the last word of the same paragraph |
| `theme.scheme.light` | the control that sets the light scheme |
| `theme.scheme.dark` | sets the dark scheme |
| `theme.contrast.on` | sets increased contrast on |
| `theme.contrast.off` | sets it off |
| `theme.accent.1` | the default accent preset |
| `theme.accent.2` | another accent preset |
| `theme.glass.on` | sets glass on |
| `theme.glass.solid` | sets glass to solid |

A scenario that names a target the arm does not place is "not run" for that arm on the Mac and "pending" on the phone, with
the target in the reason. A name outside this table is refused. How the phone plays each step:
`harness/ios-runner/AGENTS.md`.

## The stall control

Under `--lab-control stall` an arm posts the signpost `lab.stall` (subsystem `com.jkrumm.basaltlab`) once per stall it forces;
the iPhone arms also write it to their results file. Both drivers count these as the expected number of hitches.

A Mac arm started with `LAB_SIGNPOSTS=<file>` also appends each signpost it posts to that file, one
`{"signpost":<name>,"t":<ms of mach_continuous_time>}` line each, at the place it posts it. labdrive reads the file, never
the live log stream, which needs an administrator.

## Scenario files

`spec/scenarios/sNN-<name>.json`: `id`, `title` (the journey of SPEC.md), `repeats` and `warmup` (runs in a campaign, PROTOCOL.md
section 3) and `steps`. `labdrive validate spec/scenarios/*.json` checks them; an unknown key is an error. A step may carry `kpi`, the
KPIs it times.

| Op | Keys | Does |
|-|-|-|
| `reset` | | the next launch carries `--lab-reset` |
| `launch` | `screen` | starts the arm with `--lab-goto <screen>` |
| `wait_ready` | `timeout_s` (30) | waits for `lab.ready` and the frame that shows it (Mac, on Photos: the first whose `photos.grid` shows thumbnails); times `cold-start`, `warm-start` |
| `goto` | `screen` | clicks `nav.<screen>` |
| `settle` | `seconds` | waits; times `idle-cpu`, `idle-mem`, `mem-10k`, `mem-retained` |
| `wheel` | `target`, `seconds`, `velocity`, `floor`, `pulse_s` (2), `until` | scrolls down at a speed that swings between `velocity` and `floor` (points a second). `until: "end"` stops when nothing moves for 3 s, notes in the result how far the wheel turned, and `seconds` is then the limit (the iPhone runner looks and limits differently: harness/ios-runner/AGENTS.md); times `scroll-p95`, `hitch-ratio` |
| `key` | `key` (`cmd+k`), `count` | presses; times `tti` |
| `click` | `target` or `targets`, `clicks`, `count` | clicks each target, `count` times round; times `tti` |
| `drag` | `from`, `to`, `count` | presses, moves, releases |
| `type` | `text`, `interval_ms` (150) | types; every character must change something in `watch`; times `key-to-screen`. A character that changes nothing fails the run, which counts the frames since the key and leaves `<run id>-character-<n>.png`: without the character in it the key was lost, with it the frame watch missed it |
| `snap` | `name` | a PNG of the window beside the run's files |

`key`, `click` and `drag` take `expect: "change"` with `watch` (a target; default the window) and `timeout_ms` (2000): the step fails when nothing
changes there.
A `key` also takes `expect: "dismiss"`: what covers the window (a palette, a search sheet) has to leave it, so 2 % of the watched pixels differ;
a blinking caret does not pass. Return in s10 carries it: every arm closes its palette or sheet when it picks a row and leaves it open when there is
none, and the s10 query names no command, so the row is a card.
