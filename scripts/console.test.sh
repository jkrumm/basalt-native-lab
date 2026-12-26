#!/usr/bin/env bash
# Hermetic test of console.sh: stand-in factory, labdrive, caffeinate and osascript.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/bin" "$tmp/home/bin"
export T="$tmp" LAB_CONSOLE_DIR="$tmp/rows" BASALT_LAB_HOME="$tmp/home" PATH="$tmp/bin:$PATH"

stub() { printf '#!/bin/sh\n%s\n' "$2" >"$1" && chmod +x "$1"; }
stub "$tmp/bin/factory" 'printf "%s\n" "$@" >"$T/raise.$3"'
stub "$tmp/home/bin/labdrive" '[ -e "$T/locked" ] && { echo "not run (session: the console is locked)"; exit 3; }; echo "preflight: clear"'
stub "$tmp/bin/caffeinate" 'echo "$*" >>"$T/awake"'
stub "$tmp/bin/osascript" 'echo told >>"$T/told"'

c="$here/console.sh"
fail() { echo "console.test: $1" >&2; exit 1; }
# The value after a flag in one recorded raise: <issue> <flag>.
flag() { awk -v f="$2" 'p { print; exit } $0 == f { p = 1 }' "$tmp/raise.$1"; }

# Two rows queued at once: the same command, summary and done-when, which the factory joins into one Errand.
touch "$tmp/locked"
"$c" raise 1 1 "nsh-mac s01"
"$c" raise 2 1 "rune-mac snaps"
for f in --cmd --summary --done-when; do
  [[ -n "$(flag 1 $f)" && "$(flag 1 $f)" == "$(flag 2 $f)" ]] || fail "the two raises differ in $f"
done
[[ "$("$c" list | wc -l)" -eq 2 ]] || fail "both rows wait"

# Locked: nothing runs and the row stays.
rc=0; "$c" run 1 -- touch "$tmp/ran1" || rc=$?
[[ $rc == 3 && ! -e "$tmp/ran1" && -e "$LAB_CONSOLE_DIR/1" ]] || fail "a locked console keeps the row"

# The window opens: both run, the display is held, and only the last one says so.
rm "$tmp/locked"
"$c" run 1 -- touch "$tmp/ran1"
[[ -e "$tmp/ran1" && ! -e "$tmp/told" ]] || fail "row 1 runs, row 2 still waits"
"$c" run 2 -- touch "$tmp/ran2"
[[ -e "$tmp/ran2" && -e "$tmp/told" && -z "$("$c" list)" ]] || fail "row 2 runs and says the rows are done"
grep -q -- '-d -w' "$tmp/awake" || fail "the display is held awake"

# A run that closed the console stays on the list; a run that failed on its own leaves it.
rc=0; "$c" run 3 -- sh -c 'touch "$T/locked"; exit 2' || rc=$?
[[ $rc == 3 && -e "$LAB_CONSOLE_DIR/3" ]] || fail "a console lost mid-run keeps the row"
rm "$tmp/locked"
rc=0; "$c" run 3 -- false || rc=$?
[[ $rc == 1 && ! -e "$LAB_CONSOLE_DIR/3" ]] || fail "a failed run leaves the list with its own exit"

"$c" list || fail "an empty list is not a failure"

# A raise the factory refused leaves no row behind; a row raised long ago survives while its own run goes on.
stub "$tmp/bin/factory" 'exit 4'
rc=0; "$c" raise 4 1 "x" || rc=$?
[[ $rc == 4 && ! -e "$LAB_CONSOLE_DIR/4" ]] || fail "a refused raise keeps no row"
echo old >"$LAB_CONSOLE_DIR/5"
touch -t "$(date -v-23H +%Y%m%d%H%M 2>/dev/null || date -d '23 hours ago' +%Y%m%d%H%M)" "$LAB_CONSOLE_DIR/5"
"$c" run 5 -- sh -c '[ -n "$(find "$LAB_CONSOLE_DIR/5" -mmin -5)" ]' || fail "a run renews its row"

echo "console.test: ok"
