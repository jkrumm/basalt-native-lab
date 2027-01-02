#!/usr/bin/env bash
# Hermetic check of prune-build.sh over fake worktrees and a fake main checkout: what goes, what stays.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
tmp="$(cd "$(mktemp -d "${TMPDIR:-/tmp}/prune-build-test.XXXXXX")" && pwd -P)"
holder="" runner=""
trap '[[ -z "$holder$runner" ]] || kill $holder $runner 2>/dev/null; rm -rf "$tmp"' EXIT
fail() { echo "prune-build.test: $*" >&2; exit 1; }
command -v lsof >/dev/null 2>&1 || { echo "prune-build.test: skipped, no lsof"; exit 0; }

make_wt() { # <name>
  mkdir -p "$tmp/$1/core/target/debug" "$tmp/$1/nsh/target" "$tmp/$1/swift/build" "$tmp/$1/pkg/.build" "$tmp/$1/expo/build" "$tmp/$1/src/build" "$tmp/$1/arm/.cargo" "$tmp/$1/arm/target" "$tmp/$1/exact/.exact"
  touch "$tmp/$1/core/Cargo.toml" "$tmp/$1/nsh/nsh.json" "$tmp/$1/exact/app.json" "$tmp/$1/swift/project.yml" "$tmp/$1/pkg/Package.swift" "$tmp/$1/expo/build.sh" "$tmp/$1/arm/.cargo/config.toml" \
    "$tmp/$1/core/target/debug/bin" "$tmp/$1/src/build/source"
}
age() { find "$tmp/$1" -exec touch -t 202001010000 {} +; }
prune() { LAB_PRUNE_ROOT="$tmp" "$here/prune-build.sh" "$@" >/dev/null; }

make_wt idle
make_wt fresh
make_wt held
make_wt campaign
make_wt abandoned
touch "$tmp/campaign/.campaign-hold"
touch -t 202001010000 "$tmp/abandoned/.campaign-hold"
age idle
age held
find "$tmp/campaign" -type f ! -name .campaign-hold -exec touch -t 202001010000 {} +
find "$tmp/campaign" -type d -exec touch -t 202001010000 {} +
age abandoned
exec 9<"$tmp/held/core/target/debug/bin"
sleep 3600 <&9 &
holder=$!
exec 9<&-

prune 60
[[ ! -e "$tmp/idle/core/target" && ! -e "$tmp/idle/nsh/target" && ! -e "$tmp/idle/swift/build" && ! -e "$tmp/idle/pkg/.build" && ! -e "$tmp/idle/expo/build" && ! -e "$tmp/idle/arm/target" && ! -e "$tmp/idle/exact/.exact" ]] || fail "idle build output stayed"
[[ -e "$tmp/idle/src/build/source" && -e "$tmp/idle/core/Cargo.toml" ]] || fail "source was removed"
[[ -e "$tmp/fresh/core/target" ]] || fail "a fresh build dir was removed"
[[ -e "$tmp/held/core/target" ]] || fail "a held build dir was removed"
[[ -e "$tmp/campaign/core/target" ]] || fail "a campaign's build output was removed between its verbs"
[[ ! -e "$tmp/abandoned/core/target" ]] || fail "an abandoned campaign hold kept build output"

# The main checkout: each build dir on its own, its worktrees left to the worktree rule.
make_wt main
# Two arm files: one launches an app and a debug binary out of target/, the other has no build dir here.
mkdir -p "$tmp/main/arms/a" "$tmp/main/arms/a/target/bundle/My App.app/Contents" "$tmp/main/arms/a/target/release/deps" "$tmp/main/arms/a/target/debug/deps"
touch "$tmp/main/arms/a/Cargo.toml" "$tmp/main/arms/a/target/bundle/My App.app/Contents/bin" "$tmp/main/arms/a/target/release/deps/lib" \
  "$tmp/main/arms/a/target/debug/tool" "$tmp/main/arms/a/target/debug/deps/lib" "$tmp/main/arms/a/target/.rustc_info.json"
printf 'app_path = "arms/a/target/bundle/My App.app"\ntree = "arms/a/target/debug/tool --tree"\n' >"$tmp/main/arms/a/arm.toml"
age main
touch "$tmp/main/core/target/debug/bin"
mkdir -p "$tmp/main/.claude/worktrees"
make_wt main/.claude/worktrees/wt
prune_main() { LAB_PRUNE_ROOT="$tmp/main/.claude/worktrees" LAB_PRUNE_MAIN="$tmp/main" "$here/prune-build.sh" 60 >/dev/null; }
touch "$tmp/main/.campaign-hold"
prune_main
[[ -e "$tmp/main/nsh/target" && -e "$tmp/main/arms/a/target/release" ]] || fail "a campaign's main checkout was pruned"
rm "$tmp/main/.campaign-hold"
prune_main
[[ ! -e "$tmp/main/nsh/target" && ! -e "$tmp/main/swift/build" ]] || fail "idle build output of the main checkout stayed"
app="$tmp/main/arms/a/target"
[[ -e "$app/bundle/My App.app/Contents/bin" && -e "$app/debug/tool" ]] || fail "an app an arm file names was removed"
[[ ! -e "$app/release" && ! -e "$app/debug/deps" && ! -e "$app/.rustc_info.json" ]] || fail "idle intermediates beside an app stayed"
[[ -e "$tmp/main/core/target" && -e "$tmp/main/.claude/worktrees/wt/core/target" ]] || fail "a fresh build dir went with the main checkout"

# The shared Exact checkouts: the CLI and the sources stay, idle cargo output and the cache go.
make_exact() { # <commit>
  mkdir -p "$tmp/.exact-home/$1/target/lab/bin" "$tmp/.exact-home/$1/target/host-dev" "$tmp/.exact-home/$1/target/skelios" "$tmp/.exact-home/$1/cli"
  touch "$tmp/.exact-home/$1/target/lab/bin/exact" "$tmp/.exact-home/$1/target/host-dev/tool" "$tmp/.exact-home/$1/target/skelios/lib"
}
prune_exact() { LAB_PRUNE_ROOT="$tmp" LAB_PRUNE_EXACT="$tmp/.exact-home" "$here/prune-build.sh" 60 >/dev/null; }
make_exact idle
make_exact fresh
make_exact running
mkdir -p "$tmp/.exact-home/cache"
age .exact-home
touch "$tmp/.exact-home/fresh/target/skelios/lib"
exec 9<"$tmp/.exact-home/running/target/lab/bin/exact"
sleep 3600 <&9 &
runner=$!
exec 9<&-
prune_exact
[[ -e "$tmp/.exact-home/idle/target/host-dev" ]] || fail "Exact output went during a campaign"
rm "$tmp/campaign/.campaign-hold"
prune_exact
kill "$runner"
wait "$runner" 2>/dev/null || true
runner=""
idle_exact="$tmp/.exact-home/idle"
[[ ! -e "$idle_exact/target/host-dev" && ! -e "$idle_exact/target/skelios" && ! -e "$tmp/.exact-home/cache" ]] || fail "idle Exact output stayed"
[[ -e "$idle_exact/target/lab/bin/exact" && -e "$idle_exact/cli" ]] || fail "the Exact CLI or source was removed"
[[ -e "$tmp/.exact-home/fresh/target/host-dev" ]] || fail "a fresh Exact checkout was pruned"
[[ -e "$tmp/.exact-home/running/target/host-dev" ]] || fail "the output of a running Exact CLI was removed"

kill "$holder"
wait "$holder" 2>/dev/null || true
holder=""
prune 0
[[ ! -e "$tmp/held/core/target" && ! -e "$tmp/fresh/core/target" ]] || fail "idle 0 kept build output"
echo "prune-build.test: ok"
