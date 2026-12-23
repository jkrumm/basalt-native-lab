#!/usr/bin/env bash
# Hermetic: a throwaway checkout, a stand-in bundle, nothing built.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
unset LAB_DRIVER_CHECKED GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE
repo="$tmp/repo" bin="$tmp/bin"
app="$bin/labdrive.app"
mkdir -p "$repo/scripts" "$repo/spec/scenarios" "$repo/harness/labdrive/Sources" "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$here/labdrive-stamp.sh" "$repo/scripts/"
cp "$here/labdrive-shim.sh" "$bin/labdrive"
printf '#!/bin/sh\necho ran "$@"\n' >"$app/Contents/MacOS/labdrive"
chmod +x "$bin/labdrive" "$app/Contents/MacOS/labdrive"
echo one >"$repo/harness/labdrive/Sources/a.swift"
g() { git -C "$repo" -c user.name=t -c user.email=t@example.com -c commit.gpgsign=false -c core.hooksPath=/dev/null "$@"; }
g init -q
g add -A
g commit -qm one

fail() { echo "labdrive-stamp.test: $1: $out" >&2; exit 1; }
run() { out="$(cd "$repo/spec" && "$bin/labdrive" "$@" 2>&1)"; }

run run s
[[ "$out" == *"names no build commit"*"ran run s"* ]] || fail "unstamped"
"$repo/scripts/labdrive-stamp.sh" write "$app/Contents/Resources/lab-build"
run run s
[[ "$out" == *"same sources"* ]] || fail "same"
echo two >"$repo/harness/labdrive/Sources/a.swift"
run run s
[[ "$out" == *"without this tree's uncommitted edits"* ]] || fail "same commit"
g commit -qam two
run run s
[[ "$out" == *"WARNING"*"older than this tree"*"ran run s"* ]] || fail "older"
run grants
[[ "$out" == "ran grants" ]] || fail "quiet verb"
out="$(cd "$tmp" && "$bin/labdrive" campaign --root "$repo" 2>&1)"
[[ "$out" == *"WARNING"* ]] || fail "--root"
out="$(cd "$repo" && LAB_DRIVER_CHECKED=1 "$bin/labdrive" run s 2>&1)"
[[ "$out" == "ran run s" ]] || fail "already checked"
echo "labdrive-stamp.test: ok"
