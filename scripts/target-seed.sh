#!/usr/bin/env bash
# target-seed.sh: a warm cargo target/ for a new worktree, through cargo-target-seed (dotfiles; its --help is the contract).
# Without the tool or without a seed the build is cold, as in CI.
#   clone <core|tauri|rune> give that workspace a target/ when it has none; run before its first cargo run
#   args <core|tauri|rune>  the tool options of that workspace
#   refresh              detached: build a missing seed for origin/master (make deploy calls it); log in LAB_SEED_LOG
#   build                what refresh runs: one at a time, each build in a factory slot. LAB_SEED_REF (tests, measuring)
#                        replaces origin/master.
# Each workspace has seeds of its own (~/cache/basalt-native-lab-<ws>/seed): a clone falls back to the newest seed.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$here/.." && pwd)"
# shellcheck source=lab-env.sh
source "$here/lab-env.sh"
tool="$(command -v cargo-target-seed || true)"
seeds_of() { echo "${CARGO_SEED_ROOT:-$HOME/cache/basalt-native-lab-$1/seed}"; }

# --own is every source a workspace compiles that is no dependency: the tool touches it after a clone, else cargo counts an
# edit older than the seed as built. A new include_str!, include_bytes! or build.rs input outside these goes here
# (scripts/target-seed.test.sh finds the include_ ones).
options() {
  case "$1" in
    core) workspace=core own=(core tokens/out/themes.json) keys=() ;;
    # core's manifests decide what this workspace's dependencies compile to, too
    tauri) workspace=arms/tauri/app own=(arms/tauri/app arms/tauri/actions.json core tokens/out/themes.json)
      keys=(':(glob)core/**/Cargo.toml') ;;
    rune) workspace=arms/rune own=(arms/rune core tokens/out/themes.json)
      keys=(':(glob)core/**/Cargo.toml') ;;
    *) echo "target-seed.sh: unknown workspace '$1' (core|tauri|rune)" >&2; exit 2 ;;
  esac
  opts=(--name "basalt-native-lab-$1" --workspace "$workspace")
  local p
  for p in "${own[@]}"; do opts+=(--own "$p"); done
  for p in ${keys[@]+"${keys[@]}"}; do opts+=(--key-path "$p"); done
}

clone() {
  options "$1"
  [[ "${LAB_SEED:-1}" != 0 ]] || return 0 # kpi-build: a clean build stays cold
  [[ -n "$tool" && -z "${CARGO_TARGET_DIR:-}" && -d "$(seeds_of "$1")" && ! -e "$root/$workspace/target" ]] || return 0
  if ! (cd "$root" && "$tool" "${opts[@]}" clone); then
    # a clone that was not touched through would pass a check on code it never compiled
    rm -rf "${root:?}/$workspace/target"
    echo "target-seed: clone failed, this build is cold" >&2
  fi
}

refresh() {
  [[ -n "$tool" ]] || return 0
  git -C "$root" rev-parse -q --verify origin/master >/dev/null || return 0
  local log="${LAB_SEED_LOG:-$HOME/Library/Logs/basalt-lab-seed.log}"
  mkdir -p "${log%/*}"
  # A session of its own: the build outlives the deploy that started it.
  perl -MPOSIX -e 'POSIX::setsid(); exec @ARGV' "$here/target-seed.sh" build >>"$log" 2>&1 </dev/null &
  echo "target-seed: refreshing in the background, log in $log"
}

build() {
  [[ -n "$tool" ]] || { echo "target-seed: cargo-target-seed is not installed"; return 0; }
  local state="${LAB_SEED_STATE:-$HOME/cache/basalt-native-lab-seed}"
  mkdir -p "$state"
  if [[ -z "${LAB_SEED_LOCKED:-}" ]]; then
    LAB_SEED_LOCKED=1 exec lockf -t 7200 "$state/lock" "$here/target-seed.sh" build
  fi
  # A checkout of its own, so the seed is origin/master's whatever the checkout that deployed holds.
  local tree="$state/tree" ws rc=0 want
  git -C "$root" worktree remove --force "$tree" 2>/dev/null || rm -rf "$tree"
  git -C "$root" worktree prune
  git -C "$root" worktree add -q --detach "$tree" "${LAB_SEED_REF:-origin/master}"
  for ws in core tauri rune; do
    options "$ws"
    want="$(cd "$tree" && "$tool" "${opts[@]}" key)"
    if [[ -d "$(seeds_of "$ws")/$want" ]]; then
      echo "target-seed: $(date '+%F %T') $ws $want is there"
      continue
    fi
    echo "target-seed: $(date '+%F %T') building $ws $want"
    (cd "$tree" && CARGO_BUILD_JOBS="$("$tool" jobs)" factory slot run --again --name "basalt-native-lab-seed-$ws" -- \
      taskpolicy -c utility "$tool" "${opts[@]}" build -- make -C "$tree" --no-print-directory "target-seed-$ws") || rc=1
  done
  git -C "$root" worktree remove --force "$tree"
  return "$rc"
}

case "${1:-}" in
  clone) clone "${2:?usage: target-seed.sh clone <core|tauri|rune>}" ;;
  args) options "${2:?usage: target-seed.sh args <core|tauri|rune>}"; printf '%s\n' "${opts[@]}" ;;
  refresh) refresh ;;
  build) build ;;
  *) echo "usage: target-seed.sh clone|args <core|tauri|rune> | refresh | build" >&2; exit 2 ;;
esac
