#!/usr/bin/env bash
# Hermetic check of prune-build.sh over a fake worktrees directory: what goes, what stays.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
tmp="$(cd "$(mktemp -d "${TMPDIR:-/tmp}/prune-build-test.XXXXXX")" && pwd -P)"
holder=""
trap '[[ -z "$holder" ]] || kill "$holder" 2>/dev/null; rm -rf "$tmp"' EXIT
fail() { echo "prune-build.test: $*" >&2; exit 1; }
command -v lsof >/dev/null 2>&1 || { echo "prune-build.test: skipped, no lsof"; exit 0; }

make_wt() { # <name>
  mkdir -p "$tmp/$1/core/target/debug" "$tmp/$1/nsh/target" "$tmp/$1/swift/build" "$tmp/$1/pkg/.build" "$tmp/$1/expo/build" "$tmp/$1/src/build" "$tmp/$1/arm/.cargo" "$tmp/$1/arm/target"
  touch "$tmp/$1/core/Cargo.toml" "$tmp/$1/nsh/nsh.json" "$tmp/$1/swift/project.yml" "$tmp/$1/pkg/Package.swift" "$tmp/$1/expo/build.sh" "$tmp/$1/arm/.cargo/config.toml" \
    "$tmp/$1/core/target/debug/bin" "$tmp/$1/src/build/source"
}
age() { find "$tmp/$1" -exec touch -t 202001010000 {} +; }
prune() { LAB_PRUNE_ROOT="$tmp" "$here/prune-build.sh" "$@" >/dev/null; }

make_wt idle
make_wt fresh
make_wt held
age idle
age held
exec 9<"$tmp/held/core/target/debug/bin"
sleep 60 <&9 &
holder=$!
exec 9<&-

prune 60
[[ ! -e "$tmp/idle/core/target" && ! -e "$tmp/idle/nsh/target" && ! -e "$tmp/idle/swift/build" && ! -e "$tmp/idle/pkg/.build" && ! -e "$tmp/idle/expo/build" && ! -e "$tmp/idle/arm/target" ]] || fail "idle build output stayed"
[[ -e "$tmp/idle/src/build/source" && -e "$tmp/idle/core/Cargo.toml" ]] || fail "source was removed"
[[ -e "$tmp/fresh/core/target" ]] || fail "a fresh build dir was removed"
[[ -e "$tmp/held/core/target" ]] || fail "a held build dir was removed"

kill "$holder"
wait "$holder" 2>/dev/null || true
holder=""
prune 0
[[ ! -e "$tmp/held/core/target" && ! -e "$tmp/fresh/core/target" ]] || fail "idle 0 kept build output"
echo "prune-build.test: ok"
