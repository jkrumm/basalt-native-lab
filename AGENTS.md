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
sampler, stats) · `results/` · `report/` · `scripts/`.

## Core

`core/` is one Cargo workspace (toolchain pinned in `rust-toolchain.toml`): `lab-core` (SQLite db, photos, board with undo,
reader corpus, control hooks, dataset fetch and verify) and `lab-cli` (the `lab` binary: `seed`, `stats`,
`dataset fetch|verify`), plus `imageio` (display-size JPEG thumbnails: ImageIO on macOS and iOS, a portable decoder
everywhere, a disk cache of content-addressed files; read `core/imageio/AGENTS.md` before changing it). Run its checks as `make core-fmt core-clippy core-test`, under `factory slot run`. The image
files are found through `LAB_DATASET_DIR`, else `$BASALT_LAB_HOME/dataset/images`, else `~/BasaltLab/dataset/images`.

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
- **No dev servers left running**, no simulator left booted.
- Conventional commits with an empty scope.
