#!/usr/bin/env bash
# The safety of the cargo seeds (scripts/target-seed.sh): a clone keeps the seed's file times, so an edit older than the
# seed counts as built unless every own source is touched.
#   1. every include_str!/include_bytes! file of the seeded workspaces lies under an --own path of that workspace
#   2. a temp repo laid out like this one, a real seed, then edits dated before it: a clone still compiles them, where a
#      plain copy of the seed passes them (the control)
# Part 2 is skipped where cargo-target-seed is not installed (the builds are cold there).
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$here/.." && pwd)"
# shellcheck source=lab-env.sh
source "$here/lab-env.sh"
fail() { echo "target-seed-test: $*" >&2; exit 1; }

# 1. the workspaces and their path dependencies on core
for ws in core tauri rune; do
  opts=() own=()
  while IFS= read -r line; do opts+=("$line"); done < <("$here/target-seed.sh" args "$ws")
  for ((i = 0; i + 1 < ${#opts[@]}; i++)); do [[ "${opts[i]}" != --own ]] || own+=("${opts[i + 1]}"); done
  dirs=(core)
  [[ "$ws" != tauri ]] || dirs=(core/lab-core core/imageio core/theme arms/tauri/app)
  [[ "$ws" != rune ]] || dirs=(core/lab-core core/imageio core/theme arms/rune)
  found=0
  while IFS=: read -r file rest; do
    [[ -n "$file" ]] || continue
    rel="${rest#*include_*!(\"}"
    rel="${rel%%\"*}"
    dir="$(cd "$root/${file%/*}/${rel%/*}" && pwd)" || fail "$file: no directory for $rel"
    path="${dir#"$root"/}/${rel##*/}"
    covered=""
    for o in "${own[@]}"; do [[ "$path" != "$o" && "$path" != "$o"/* ]] || covered=1; done
    [[ -n "$covered" ]] || fail "$ws: $file includes $path, which no --own path covers (options() in scripts/target-seed.sh)"
    found=$((found + 1))
  done < <(cd "$root" && git grep -E 'include_(str|bytes)!\("' -- "${dirs[@]/%//*.rs}" || true)
  (( found > 0 )) || fail "$ws: found no include_ line, so the scan is broken"
done

# 2.
command -v cargo-target-seed >/dev/null 2>&1 || { echo "target-seed-test: clone part skipped, no cargo-target-seed"; exit 0; }
tmp="$(mktemp -d "${TMPDIR:-/tmp}/seed-test.XXXXXX")"
tmp="$(cd "$tmp" && pwd -P)"
trap 'rm -rf "$tmp"' EXIT
unset CARGO_TARGET_DIR RUSTC_WRAPPER MAKEFLAGS MFLAGS
export GIT_CONFIG_NOSYSTEM=1 CARGO_INCREMENTAL=0
repo="$tmp/repo"
mkdir -p "$repo/scripts" "$repo/core/theme/src" "$repo/arms/tauri/app/src" "$repo/tokens/out"
cp "$here/target-seed.sh" "$here/lab-env.sh" "$repo/scripts/"
cp "$root/rust-toolchain.toml" "$repo/"
cd "$repo"
printf '[workspace]\nresolver = "3"\nmembers = ["theme"]\n' >core/Cargo.toml
printf '[package]\nname = "theme"\nversion = "0.1.0"\nedition = "2024"\n' >core/theme/Cargo.toml
echo 'const _: () = assert!(include_str!("../../../tokens/out/themes.json").len() == 3);' >core/theme/src/lib.rs
printf '[package]\nname = "app"\nversion = "0.1.0"\nedition = "2024"\n[workspace]\n[dependencies]\ntheme = { path = "../../../core/theme" }\n' >arms/tauri/app/Cargo.toml
echo 'const _: () = assert!(include_str!("../../actions.json").len() == 3);' >arms/tauri/app/src/lib.rs
printf '{}\n' >tokens/out/themes.json
printf '{}\n' >arms/tauri/actions.json
printf 'target\n' >.gitignore
for w in core arms/tauri/app; do (cd "$w" && cargo generate-lockfile --offline -q); done
git init -q
git add -A
git -c user.name=t -c user.email=t@example.com -c commit.gpgsign=false commit -qm base

check() { (cd "$repo/$1" && cargo check --offline -q >"$tmp/out" 2>&1); }
for ws in core tauri; do
  dir=core; [[ "$ws" != tauri ]] || dir=arms/tauri/app
  opts=()
  while IFS= read -r line; do opts+=("$line"); done < <(scripts/target-seed.sh args "$ws")
  export CARGO_SEED_ROOT="$tmp/seeds/$ws" # the tool's override is one seed directory, so one per workspace here
  cargo-target-seed "${opts[@]}" build -- cargo check --offline -q >"$tmp/out" 2>&1 || fail "$ws: no seed: $(cat "$tmp/out")"
  rm -rf "$dir/target"
done

# each edit breaks an assert and is dated before the seeds
for edit in "core tokens/out/themes.json" "tauri arms/tauri/actions.json" "tauri tokens/out/themes.json"; do
  read -r ws file <<<"$edit"
  dir=core; [[ "$ws" != tauri ]] || dir=arms/tauri/app
  export CARGO_SEED_ROOT="$tmp/seeds/$ws"
  echo changed >>"$file"
  git ls-files | while IFS= read -r f; do touch -t 202001010000 "$f"; done
  cp -cR "$CARGO_SEED_ROOT"/* "$dir/target" 2>/dev/null || cp -R "$CARGO_SEED_ROOT"/* "$dir/target"
  if [[ "$ws" == core ]]; then check "$dir" || fail "control $edit: a plain copy of the seed compiled the edit, so this test proves nothing"; fi
  rm -rf "$dir/target"
  scripts/target-seed.sh clone "$ws" >"$tmp/out" 2>&1 || fail "$edit: clone: $(cat "$tmp/out")"
  [[ -d "$dir/target" ]] || fail "$edit: no clone: $(cat "$tmp/out")"
  ! check "$dir" || fail "$edit: an edit older than the seed was not compiled"
  grep -q 'assertion failed' "$tmp/out" || fail "$edit: another error: $(cat "$tmp/out")"
  rm -rf "$dir/target"
  git checkout -q .
done
echo "target-seed-test: ok"
