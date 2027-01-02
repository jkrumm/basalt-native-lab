# Basalt Native Lab: agent rules

A public lab that builds one fixed-spec app, Basalt Lab, in twelve arms (Rune, SwiftUI + AppKit, Tauri 3 on CEF and on wry,
Native Shell and Expo Exact for the Mac; Rune iOS, SwiftUI, Expo, Native Shell, NitroUI and Expo Exact for the iPhone) on one shared Rust core and the basalt-ui token set, and measures
them by one protocol. The outcome is a comparison Report with a desktop call and a mobile call.

Read first: `docs/SPEC.md` (what every arm builds) and `docs/PROTOCOL.md` (how anything is measured). They are decided;
an arm's change never edits them.

## Layout

`core/` (Rust workspace: lab-core, imageio, theme, ffi, cli) · `tokens/` (DTCG in, Swift, Uniwind and Rust out) ·
`probes/` (one system or rendering item tried per stack, outside the arms; read `probes/README.md` before adding one) · `dataset/` (manifest and reader corpus; image files live outside git) · `spec/` (scenarios, PARITY.md, loc.toml,
a11y.md, evaluation.md) · `arms/<rune|swift|tauri|expo|nsh|nitro|exact>/` (each with `arm.toml` and a hello twin) · `harness/` (labdrive, ios-runner,
sampler, stats, owner) · `results/` · `report/` · `scripts/`.

## Core

`core/` is one Cargo workspace (toolchain pinned in `rust-toolchain.toml`): `lab-core` (SQLite db, photos, board with undo,
reader corpus, control hooks, dataset fetch and verify) and `lab-cli` (the `lab` binary: `seed`, `stats`,
`dataset fetch|verify`), plus `theme` (the token sets as `ThemeSet` values over `include_str!` of `tokens/out/themes.json`) and `imageio` (display-size JPEG thumbnails: ImageIO on macOS and iOS, a portable decoder
everywhere, a disk cache of content-addressed files; read `core/imageio/AGENTS.md` before changing it). Run its checks as `make core-fmt core-clippy core-test`, under `factory slot run`. Both fetches (`lab dataset fetch`, `make dataset-fetch`) write the manifest beside the images, and every arm
seeds an empty database from that copy (the Tauri arm takes `LAB_MANIFEST` first, `core/ffi` its dataset directory). The image
files are found through `LAB_DATASET_DIR`, else `$BASALT_LAB_HOME/dataset/images`, else `~/BasaltLab/dataset/images`;
`make dataset-fetch` also leaves one inside a set `LAB_DATASET_DIR`.

A new worktree's `core/target`, `arms/tauri/app/target` and `arms/rune/target` are clones of a seed (`scripts/target-seed.sh`,
`cargo-target-seed`): every make target that compiles one of them clones (Rune: the gate's `rune-check` only, the bundle targets do not) before its first cargo run, `make deploy` builds a
missing seed for origin/master in the background, and no tool or seed means a cold build. A compile step a gate gains goes into
`mk/seed.mk`; a source outside `options()` that a crate includes or a build.rs reads goes there, else a clone passes stale.

`core/ffi` (read its `AGENTS.md` before changing it, its `README.md` to call it) is the one UniFFI surface for the Swift and Expo arms:
`make ffi-xcframework` builds the Swift package `LabCore` (`core/ffi/swift`), `make ffi-rn` the npm package `react-native-lab-core`
(`core/ffi/rn`); their output is untracked. `make ffi-swift-test` calls every method from Swift (a step of `arm-swift.yml`).

## CI

`make check-fast` runs the formats, lints and script tests before any cargo build. It compiles core, the sampler,
hello-core, the Tauri web check and the slow script tests only where the branch or the working tree changes a file they
read, against origin/master; `scripts/changed.sh` lists those files. A new cargo check gets a `gate-*` target on the
Makefile's last `check-fast` line.

`make check-branch` is the gate before a landing (`checks.full`): the fast tier, every check that needs no Xcode, and `make exact-swift-check`. No gate waits
for a hosted Mac: the batch judges Apple code after it landed. `full.yml` (`project.yaml` `batch`: ten landed changes or an hour
after the first) runs on GitHub's hosted Macs and runners only the suites whose files changed since the branch `green`, the
newest master commit a full run passed; a red suite runs again until repaired, and `land` and the merge guard judge master by
that run. The suites: the core's Apple paths and Swift package, the Mac driver, the arms' Swift, Rune, Tauri, Expo, NitroUI and
Native Shell builds and tests, NitroUI's testability commands (a job of its own in `arm-nitro.yml`), and the Exact arm's check,
Mac app and simulator app (`arm-exact.yml`, `make exact-check exact-package`; its hello twins only by hand). The Native Shell
hello twins are in no batch. `make hosted` starts the suites a branch touches before it
lands, by hand, for a risky Apple change (commit first; up to 45 min, no slot). `make apple` (every Apple suite) and `make build`
(release builds) run them here, by hand only. Signed builds, device builds and measurements stay on the dev host.

A part that was green on the same content of the files it reads, in any worktree of the last 7 days, is not run again. A new Apple suite is a part in `scripts/changed.sh`, a line of `suites` in
`scripts/hosted.sh` and a step of that workflow, a new workflow also a job of `full.yml`; a file its tests read and the list
omits is a suite no batch runs for it.
A change of `scripts/changed.sh` counts for a part only where its list or the logic around the lists changed (`gate`, `hosted`: any change).
`make check`, CI and a checkout without origin/master run every local part; `make hosted` follows the branch's change,
and takes every suite only without origin/master.

Where `factory` exists the fast tier runs core, the Tauri web check and `statics` (Expo statics, tokens) as the
project.yaml steps of those names (`scripts/step.sh`), which a Linux step host may take; CI and other checkouts run the same
targets directly. What only Apple compiles of the core (ImageIO, signposts) is `make core-apple`, a job of `apple.yml`. The checks hold no outer slot (`checks.ownSlots`): a new heavy part goes through `scripts/step.sh`, an
Apple one through `scripts/apple-slot`.

`check.yml` runs `make ci-core hello-core-test` on every push; the sampler is macOS only and is
checked on the dev host alone. No workflow with a hosted Mac job runs on a push: each takes `workflow_call` (from `full.yml`) and
`workflow_dispatch` (by hand, and `scripts/hosted.sh` on a `hosted/*` ref), both with the commit as `sha`. No workflow may start
on a push to `green`. `make nsh-check` (`lab-nsh` and every app under `arms/nsh`, no Apple tool) is
the factory step `nsh` (`docker/step-nsh/Dockerfile`), no part of `make check`; `arm-nsh.yml` runs it in that image on Linux,
and `make nsh-crate nsh-package` (the module's Mac lints and tests, unsigned Mac and simulator builds; the hello twins only with the input `twins`) on a hosted Mac. `tauri.yml` runs `make tauri-web-check` on Linux and
`make tauri-test` on a hosted Mac; a run whose failed jobs never got a runner is re-run once
(`rerun-unacquired.yml`, `scripts/rerun-unacquired.sh`), so a real failure stays red. It covers `full`, `tauri`, `arm-swift`, `expo`, `arm-rune`, `arm-nsh`, `arm-nitro`, `arm-exact` and `apple`; a new hosted-macOS workflow adds its name to `workflows:`.

## Harness

`harness/sampler` (own Cargo workspace; read its `AGENTS.md`) is the external sampler, the run gates, `env.json`, the results files and `make report-data CAMPAIGN=c`, which refuses a campaign that mixes core sha, dataset hash or Rune rev. Its checks are `make harness-check`, part of `make check-fast` when the branch touches it. The run gates leave kernel_task and the processes listed (by name or command line) in `~/.config/basalt-native-lab/gate-baseline` (per host, never in git) out of the 5 % per-process rule and cap their sum at 150 % of one core.

A campaign is `make campaign STEP=<verb> TAG=campaign-<n>` (`scripts/campaign.sh`, whose header says what each does):
`freeze`, `prepare`, `mac`, `phone`, `builds`, `close`. `freeze` (unless `CAMPAIGN_SHORT=1`), `mac` and `phone` run only inside a quiet window the owner
sets (`factory queue quiet`), and `builds` needs a load under 1 for a `campaign-<n>` tag; each can be repeated alone. Any other tag is a snapshot,
which skips the freeze and keeps a run whose gate failed.

`spec/a11y.md` is the 20-item accessibility list (`labdrive a11y`, `run.sh a11y`); `make arm-check ARM=id` scores testability, and
`make kpi-loc|kpi-size|kpi-build|kpi-change` take LOC, bundle size, build time and the change record (`scripts/kpi-*.sh`, `CAMPAIGN=c` records; arm keys in `spec/arm-toml.md`).
Before recording an arm's change C1 (`results/change/`), Read `spec/change.md`: `scripts/change-record.sh` writes the record.

`harness/labdrive` (Swift; before changing it, Read its `AGENTS.md`) drives any Mac arm from `spec/scenarios/*.json` and times its frames: `make labdrive` installs the signed
bundle, `make labdrive-test` runs its tests, `make measure LANE=agent|owner ARMS=<ids|all> CAMPAIGN=<tag>` runs a lane. `spec/arm-toml.md` says what an
arm file gives the harness: the targets, the process family, the testability commands.

Before you change an arm's Photos grid, signposts, controls, reset or a PARITY mark, Read `spec/comparability.md`: a slip there bends a number
and turns no check red.

## Rune arm

Before you edit anything under `arms/rune/`, Read `arms/rune/AGENTS.md`.

## Tauri arm

Before you edit anything under `arms/tauri/`, Read `arms/tauri/AGENTS.md`. Before you edit the app, read [arms/tauri/web/AGENTS.md](arms/tauri/web/AGENTS.md) and [arms/tauri/web/DESIGN.md](arms/tauri/web/DESIGN.md).

## Swift arm

Before you edit anything under `arms/swift/`, Read `arms/swift/AGENTS.md`.

## Expo arm

Before you edit anything under `arms/expo/`, Read `arms/expo/AGENTS.md`.

## Native Shell arm

Before you edit anything under `arms/nsh/`, Read `arms/nsh/AGENTS.md`.

## NitroUI arm

Before you edit anything under `arms/nitro/`, Read `arms/nitro/AGENTS.md`.

## Exact arm

Before you edit anything under `arms/exact/`, Read `arms/exact/AGENTS.md`.

## iPhone runner

`harness/ios-runner` (read its `AGENTS.md`) is the one XCUITest bundle that drives any iPhone arm by bundle id from
`spec/scenarios`. `make ios-selftest` plays 10 swipes against the system Settings app and prints the Animation Hitches
count; `make measure LANE=phone ARMS=<ids|all|none> CAMPAIGN=<tag>` runs the phone lane (a phone away marks every cell
"pending", exit 0). `scripts/ios-device.sh` resolves the paired phone. Both run in the Apple slot.

## Owner lane

`harness/owner/` (read its `AGENTS.md` before changing it) is the kit the owner runs on the MacBook: `make deploy-kit`,
`make rating-set CAMPAIGN=c`, `make collect-owner CAMPAIGN=c`.

## Tokens

Before you change anything under `tokens/`, Read `tokens/AGENTS.md`: the DTCG export, the generated outputs and their checks.

## Delivery

`make deploy` pushes each changed Mac and iPhone arm; an away MacBook leaves the deploy pending with exit 0, not failed. Before a deploy, `make verify`, `make version`, or a change to `mk/deliver.mk` or the delivery scripts, Read `docs/delivery.md`.

## Rules

- **Public repo.** No hostnames, IPs, private repo names, personal data or secrets in files, commits or issues. Code copied
  from the owner's private apps carries a provenance line without the repo's name.
- **Comparability over speed.** PROTOCOL.md section 3 binds every arm: the same dataset, core commit and drivers; exact
  pins; idiomatic code only; the Photos grid virtualized.
- **Parity marks, not chases.** An item a stack cannot do is marked in `spec/PARITY.md` (`not possible` or `blocked`)
  with the upstream issue. Two failed attempts end the attempt.
- **Upstream issues** (Rune, Tauri, uniffi-bindgen-react-native, Uniwind) are filed with a minimal repro after a search for
  a duplicate. Rune takes issues only, never pull requests. A basalt-ui gap is filed on basalt-ui, never worked around.
- **Rune is pinned** to one dev rev in `arms/rune/Cargo.toml`; it moves only in a row that names the bump.
- **Apple builds run through `scripts/apple-slot`** (a factory test slot of the apple class, one holder at a time across
  repos; no lock file). Never run xcodebuild, `cargo tauri build`, Expo prebuild builds or Rune bundles outside it on the
  dev host; `make apple-slot-test` covers it. What only compiles, or runs tests that touch nothing outside the worktree,
  takes `apple-slot --build`: an ordinary slot. Either way the step always runs, green tree or not, so what it leaves exists. The Apple slot is for a simulator, a device, an app window, a signing
  identity and a measured run. Every
  mode puts `scripts/xcode-shim` first on PATH: an `xcodebuild` under it, a script's own too, gets `-jobs ${APPLE_JOBS:-4}`
  on a build or test and `-collect-test-diagnostics never` on a test, unless it names its own (`xcrun xcodebuild` passes it
  by). Each mode also exports that number as `CARGO_BUILD_JOBS` and `CMAKE_BUILD_PARALLEL_LEVEL`, unless the
  caller set them. `APPLE_JOBS=0` adds no `-jobs` and exports neither: `kpi-build` sets it, build seconds are a lab figure.
- **No dev servers left running**, no simulator left booted by hand: `apple-slot --sim` boots the simulator it names, keeps it
  up for the next step and shuts it down after ten quiet minutes, or three minutes after the step under memory pressure; a step
  without --sim shuts a pending one down only under memory pressure, and `apple-slot --alone` (a measured run) shuts every
  simulator down before its step.
  A simulator is booted inside the slot step that uses it and an existing one is reused, none is created per run (a first boot
  costs the host minutes).
- **Build output idle for 60 minutes is deleted**, in worktrees, the main checkout and the shared Exact checkouts under `~/BasaltLab/exact` (all of `target/` but the CLI, so the next Exact build is cold; outbox job, `scripts/prune-build.sh`): the next build recreates it. The apps the arm files name stay in the main checkout, and a checkout a campaign holds (`.campaign-hold`, up to 7 days) is left whole.
- Conventional commits with an empty scope.
