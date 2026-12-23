# Basalt Native Lab: agent rules

A public lab that builds one fixed-spec app, Basalt Lab, in six arms (Rune, SwiftUI + AppKit, Tauri 3 on CEF and on wry
for the Mac; Rune iOS, SwiftUI and Expo for the iPhone) on one shared Rust core and the basalt-ui token set, and measures
them by one protocol. The outcome is a comparison Report with a desktop call and a mobile call.

Read first: `docs/SPEC.md` (what every arm builds) and `docs/PROTOCOL.md` (how anything is measured). They are decided;
an arm's change never edits them.

## Layout

`core/` (Rust workspace: lab-core, imageio, theme, ffi, cli) · `tokens/` (DTCG in, Swift, Uniwind and Rust out) ·
`dataset/` (manifest and reader corpus; image files live outside git) · `spec/` (scenarios, PARITY.md, loc.toml,
a11y.md) · `arms/<rune|swift|tauri|expo>/` (each with `arm.toml` and a hello twin) · `harness/` (labdrive, ios-runner,
sampler, stats, owner) · `results/` · `report/` · `scripts/`.

## Core

`core/` is one Cargo workspace (toolchain pinned in `rust-toolchain.toml`): `lab-core` (SQLite db, photos, board with undo,
reader corpus, control hooks, dataset fetch and verify) and `lab-cli` (the `lab` binary: `seed`, `stats`,
`dataset fetch|verify`), plus `theme` (the token sets as `ThemeSet` values over `include_str!` of `tokens/out/themes.json`) and `imageio` (display-size JPEG thumbnails: ImageIO on macOS and iOS, a portable decoder
everywhere, a disk cache of content-addressed files; read `core/imageio/AGENTS.md` before changing it). Run its checks as `make core-fmt core-clippy core-test`, under `factory slot run`. Both fetches (`lab dataset fetch`, `make dataset-fetch`) write the manifest beside the images, and every arm
seeds an empty database from that copy (the Tauri arm takes `LAB_MANIFEST` first, `core/ffi` its dataset directory). The image
files are found through `LAB_DATASET_DIR`, else `$BASALT_LAB_HOME/dataset/images`, else `~/BasaltLab/dataset/images`;
`make dataset-fetch` also leaves one inside a set `LAB_DATASET_DIR`.

`core/ffi` (read its `AGENTS.md` before changing it, its `README.md` to call it) is the one UniFFI surface for the Swift and Expo arms:
`make ffi-xcframework` builds the Swift package `LabCore` (`core/ffi/swift`), `make ffi-rn` the npm package `react-native-lab-core`
(`core/ffi/rn`); their output is untracked. `make ffi-swift-test` calls every method from Swift (part of `make check`).

## CI

`make check-fast` runs the formats, lints and script tests before any cargo build. It compiles core, the sampler,
hello-core, the Tauri web check and the slow script tests only where the branch or the working tree changes a file they
read, against origin/master; `scripts/changed.sh` lists those files. `make check`, CI and a checkout without origin/master
run all of them. A new cargo check gets a `gate-*` target on the Makefile's last `check-fast` line.

`check.yml` runs `make ci-core hello-core-test` and is the run the merge guard judges; the sampler is macOS only and is
checked on the dev host alone. `tauri.yml` runs `make tauri-web-check` on Linux and
`make tauri-test` on a hosted Mac; a run whose failed jobs never got a runner is re-run once
(`rerun-unacquired.yml`, `scripts/rerun-unacquired.sh`), so a real failure stays red. It covers `tauri` and `arm-swift`; a new hosted-macOS workflow (arm-rune, arm-expo) adds its name to `workflows:`.

## Harness

`harness/sampler` (own Cargo workspace; read its `AGENTS.md`) is the external sampler, the run gates, `env.json`, the results files and `make report-data CAMPAIGN=c`, which refuses a campaign that mixes core sha, dataset hash or Rune rev. Its checks are `make harness-check`, part of `make check-fast` when the branch touches it. The run gate's load rule lets kernel_task and the host's named always-on processes (baseline file outside git, cap 150 % of one core) sit outside the 5 % per-process rule: `harness/sampler/AGENTS.md` has the file and the cap.

`spec/a11y.md` is the 20-item accessibility list (`labdrive a11y`, `run.sh a11y`); `make arm-check ARM=id` scores testability, and
`make kpi-loc|kpi-size|kpi-build` measure LOC, bundle size and build time (`scripts/kpi-*.sh`, `CAMPAIGN=c` records; arm keys in `spec/arm-toml.md`).

`harness/labdrive` (Swift; before changing it, Read its `AGENTS.md`) drives any Mac arm from `spec/scenarios/*.json` and times its frames: `make labdrive` installs the signed
bundle, `make labdrive-test` runs its tests, `make measure LANE=agent|owner ARMS=<ids|all> CAMPAIGN=<tag>` runs a lane. `spec/arm-toml.md` says what an
arm file gives the harness: the targets, the process family, the testability commands.

## Tauri arm

`arms/tauri/` builds two binaries from one frontend: `web/` (React 19 and basalt-ui 3, Vite), `app/` (the `lab-tauri` crate: the
shell, the port, the image scheme, linked to `lab-core`), `cef/` and `wry/` (a thin binary and an `arm.toml` each, one
runtime per Cargo workspace and `target/`). `actions.json` is the one action table: the native menu is built from it
(`app/src/actions.rs`) and the frontend registers the same ids with `defineCommands` (`web/src/lab/commands.tsx`); the
accelerators are the menu's, no command carries a chord. Motion is `motion/react` on the one SPEC SH6 spring
(`web/src/lab/spring.ts`); the router's own view transition is off, and the thumbnail-to-viewer flight is `routes/photos/-flight.tsx`. Glass is `AppShell material` from Theme › Glass; wry also lays Tauri's Liquid Glass window effect under a transparent page (`wry/tauri.conf.json`, cleared paint in `web/src/index.css`), while the CEF webview is opaque and gets the CSS glass only. `thumbSrc(id, px)` (`web/src/lab/image.ts`) is the one image
transport. Photos is `web/src/routes/_app/photos.tsx` over its parts in `routes/photos/`;
its reads are `web/src/queries/photos.ts` and `app/src/photos.rs`. The Board is `web/src/routes/board/` (the `-` prefix keeps the router off) over one command, `lab_board`
(`app/src/board.rs`): an `Op` in, the whole board out, undo and redo being the core's history. Reader is `web/src/routes/_app/reader.tsx` over `routes/reader/`; its corpus is
`dataset/reader`, shipped as the bundle resource `reader/` (both `tauri.conf.json`; `LAB_READER` overrides) and read by `app/src/reader.rs`. CEF's configured height is the content's, wry's the window's: CEF has 768 and wry 800, both a 1280 x 800 window. Before you edit the app, read [arms/tauri/web/AGENTS.md](arms/tauri/web/AGENTS.md) and
[arms/tauri/web/DESIGN.md](arms/tauri/web/DESIGN.md). Checks: `make tauri-web-check`, `make tauri-test`; builds:
`scripts/apple-slot make tauri-build ARM=cef|wry`. `arms/tauri/hello` stays the spike's twins.

## Swift arm

`arms/swift/` is one XcodeGen project (`project.yml`, the generated project is untracked): `LabMac`, `LabPhone` (its screens are
placeholders until their rows), their hello twins (the same sources with `HELLO`), `LabMacTests` and `LabPhoneTests`. `Packages/LabKit` holds what both
platforms share (port, signposts, paths, the runner) over the core's `LabCore` package and a link to the generated tokens;
never run an in-place rewrite over that link. Mac screens are `LabMac/<Screen>/`, iPhone screens `LabPhone/<Screen>/`, so
two screen rows never write one file; `LabMac/App/` is the shell and `Actions.swift` the one action table (SH4). Call
`model.react` for the reaction to an input, so the input-delay control and `lab.presented` cover it. `arm.toml` is
swift-mac's plus a `[swift-ios]` table; `arm-ios.toml` is what delivery reads. Files adapted from OpenBoard say so
(`NOTICE`). Targets: `make swift-build-mac swift-test swift-lint` and `APP_SNAPSHOT=<dir> make swift-snap` (Debug only,
with `APP_STRESS=<rounds>`; it fails while any LabMac runs; a snapshot does not draw Liquid Glass, so the sidebar is blank in it: `labdrive` sees it). The Reader
(`LabMac/Reader/`, Textual) is also blank in a snapshot below its toolbar. Its `ScrollViewReader` sees the contents list too,
so a section's scroll id is a string, and a far jump repeats until the section stands still (a lazy row has no height yet). On the
iPhone, `make swift-build-phone swift-test-phone swift-snap-phone` run on the pinned simulator (PNGs in
`/tmp/swift-phone-shots`, never a measured number); `LabPhone/App/DetailSheet.swift` is how a screen opens a detail (SH5).
The iPhone arms share the photos in the App Group `group.com.jkrumm.basaltlab` (`LabKit.datasetURL()`, its
`Library/dataset`, filled by `make dataset-phone`); the port there also writes its footprint every second and at each `lab.ready` to `Documents/lab-footprint.jsonl`, the source of the phone's memory cells.

## iPhone runner

`harness/ios-runner` (read its `AGENTS.md`) is the one XCUITest bundle that drives any iPhone arm by bundle id from
`spec/scenarios`. `make ios-selftest` plays 10 swipes against the system Settings app and prints the Animation Hitches
count; `make measure LANE=phone ARMS=<ids|all|none> CAMPAIGN=<tag>` runs the phone lane (a phone away marks every cell
"pending", exit 0). `scripts/ios-device.sh` resolves the paired phone. Both run in the Apple slot.

## Owner lane

`harness/owner/` (read its `AGENTS.md` before changing it) is the kit the owner runs on the MacBook: `make deploy-kit`,
`make rating-set CAMPAIGN=c`, `make collect-owner CAMPAIGN=c`.

## Tokens

`tokens/dtcg/` is basalt-ui's DTCG export, committed, from the exact basalt-ui in `tokens/package.json`; `make tokens` re-exports it (network)
and rebuilds `tokens/out/` with the lab's own builders (`tokens/build.ts`, `tokens/src/`: no Style Dictionary, no Terrazzo, no CSS
parsing): `swift/BasaltTokens.swift` (dynamic NSColor and UIColor, accent presets, scalars), `uniwind/themes.css` (one
`@variant` per set) and `themes.json` (what `core/theme` embeds). Never edit `tokens/out/` or `tokens/dtcg/` by hand: `make
tokens-check` rebuilds from the committed export in a temp dir and fails naming the file that differs; `make tokens-export-check` does the same
for the export against the pinned basalt-ui. Four sets ship (light, dark, light-contrast, dark-contrast), all from the export, none `pending`.
`USE_CONTRAST` false in `tokens/build.ts` is the fallback: it turns the two contrast sets into `pending` copies of light and dark. A gap in the export is
filed on basalt-ui, never patched here. Checks: `make tokens-check tokens-test` (both in `check-fast`).

## Delivery

Deploy and the outbox job copy a differing `dataset/manifest.json` to the MacBook. `make deploy [ARMS=ids]` builds, Developer ID signs and pushes every Mac arm whose version (0.1.N, N = commits touching the first path segment of the arm directory (`arms/tauri` for both Tauri arms),
`core`, `tokens`) differs from the MacBook's `installed.json`; `make arm-release ARM=id` is its build door (the arm's
`make -C arms/<dir> release ARM=id` in the Apple slot, then the version and `LabSha` stamped, never committed).
`make notarize TAG=campaign-<n>` notarizes, staples and pushes the arms and writes `results/<tag>/notarize.json`;
A built zip waits in the outbox
(`$XDG_STATE_HOME/basalt-lab/outbox`, the newest version per arm) until the MacBook takes it: an away MacBook leaves the
deploy pending with exit 0 (a refused ssh login is not away: deploy, flush and verify fail), and the `com.jkrumm.basalt-native-lab-outbox` job (`make outbox-setup`, every 600 s, from the
main checkout) pushes it later. Never raise an Errand to wake the MacBook. `make verify` prints what the MacBook holds and
fails on an arm that is neither installed nor pending. `make deploy` then installs each changed iPhone arm
(`platform = "ios"` in `arms/<dir>/arm-ios.toml`) on the paired iPhone with devicectl, development signed: the Mac part decides the
exit code, `make arm-device ARM=id` is the iPhone build door (the arm's `make -C arms/<dir> device`, the version and LabSha
stamped by the build), and a phone that is away is skipped and recorded in `$XDG_STATE_HOME/basalt-lab/deploy-ios.jsonl`
(`LAB_DEVICE=none` forces that path); `make verify` ends with the phone's table, "iphone: unreachable (pending)" when it is away.
The MacBook's alias is `MACBOOK_SSH` (env or
`~/.config/basalt-native-lab/env`). An arm's name in a zip and in `installed.json` is its id with `-` as `_` (the installer
cuts a zip name at the first dash). Scripts: `scripts/arms.sh`, `deploy.sh`, `mac-deploy.sh`, `lab-outbox.sh`, `outbox-setup.sh`, `ios-deploy.sh`, `mac-sign.sh`, `mac-notarize.sh`,
`lab-verify.sh`, `verify-signature.sh`, `apple-credentials.sh`; targets in `mk/deliver.mk`.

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
- **Apple builds run through `scripts/apple-slot`** (the host-wide lock shared with the other Apple repos, then a factory
  slot). Never run xcodebuild, `cargo tauri build`, Expo prebuild builds or Rune bundles outside it on the dev host.
  Waiting runs take the lock in the order they asked, and the checks of a `factory land` (`FACTORY_LANDING`, `window`
  before `line`) go before them; `make apple-slot-test` covers it.
- **No dev servers left running**, no simulator left booted by hand: `apple-slot --sim` keeps one up for the next step and
  shuts it down after ten quiet minutes or under memory pressure.
- **Build output of a worktree idle for 60 minutes is deleted** (outbox job, `scripts/prune-build.sh`): the next build recreates it.
- Conventional commits with an empty scope.
