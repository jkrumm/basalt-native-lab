#!/usr/bin/env bash
# Hermetic test of change-record.sh: a temp repository with a base, a head and one fix commit.
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
tmp="$(mktemp -d "${TMPDIR:-/tmp}/change-record-test.XXXXXX")"
trap 'rm -rf "$tmp"' EXIT
fail() { echo "change-record-test: $*" >&2; exit 1; }
expect() { [[ "$1" == "$2" ]] || fail "$3: got '$1', want '$2'"; }

repo="$tmp/repo"
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.com GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.com
git init -q "$repo"
mkdir -p "$repo/scripts" "$repo/arms/demo/src" "$repo/arms/demo/gen" "$repo/elsewhere"
cp "$root/scripts/change-record.sh" "$repo/scripts/"
save() { git -C "$repo" add -A && git -C "$repo" commit -qm "$1" && git -C "$repo" rev-parse HEAD; }

printf 'a\nb\nc\n' >"$repo/arms/demo/src/app.txt"
printf 'one\ntwo\nthree\nfour\n' >"$repo/arms/demo/src/old.txt"
base="$(save base)"

# head: 2 added, 1 removed in app.txt, 1 added in a test, a rename that moves no line; the rest is not counted.
printf 'a\nB\nc\nd\n' >"$repo/arms/demo/src/app.txt"
git -C "$repo" mv arms/demo/src/old.txt arms/demo/src/new.txt
printf 't\n' >"$repo/arms/demo/src/app.test.txt"
printf 'x\n' >"$repo/arms/demo/bun.lock"
printf 'x\n' >"$repo/arms/demo/gen/schema.json"
printf '/* @generated */\nx\n' >"$repo/arms/demo/src/theme.css"
printf 'x\n' >"$repo/elsewhere/file.txt"
head="$(save head)"

printf 'a\nB\nc\ne\n' >"$repo/arms/demo/src/app.txt"
printf 'x\ny\n' >"$repo/arms/demo/bun.lock"
fix="$(save fix)"

run() { LAB_RESULTS="$tmp/results" C1_SPEC_CORRECT=false "$repo/scripts/change-record.sh" demo "$@"; }
run "$base" "$head" 2026-01-01T10:00:00Z 2026-01-01T10:06:34Z "$fix" >/dev/null
record="$tmp/results/change/demo.json"
get() { jq -rc "$1" "$record"; }
expect "$(get '[.files, .lines_added, .lines_removed, .lines]')" '[3,3,1,4]' "the counts"
expect "$(get '[.minutes, .spec_correct_at_green, .head]')" "[6.6,false,\"$head\"]" "minutes, the mark and head"
expect "$(get '.fixes')" "[{\"sha\":\"$fix\",\"files\":1,\"lines_added\":1,\"lines_removed\":1,\"lines\":2}]" "the fix"

! run "$head" "$head" 2026-01-01T10:00:00Z 2026-01-01T10:06:00Z 2>/dev/null || fail "a record without a counted file was written"
! run "$head" "$base" 2026-01-01T10:00:00Z 2026-01-01T10:06:00Z 2>/dev/null || fail "a base after head was taken"
! run "$base" "$head" 2026-01-01T10:00:00Z 2026-01-01T10:06:00Z "$base" 2>/dev/null || fail "a fix before head was taken"
! run "$base" "$head" 2026-01-01T10:06:00Z 2026-01-01T10:00:00Z 2>/dev/null || fail "a green before the start was taken"
! "$repo/scripts/change-record.sh" demo "$base" "$head" 2026-01-01T10:00:00Z 2026-01-01T10:06:00Z 2>/dev/null ||
  fail "a record without C1_SPEC_CORRECT was written"
echo "change-record-test: ok"
