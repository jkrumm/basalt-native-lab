#!/usr/bin/env bash
# Hermetic test of swift-snap.sh: a fake `ps` stands for the process table, a fake app for LabMac.
set -eu

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
mkdir "$tmp/bin" "$tmp/shots"
export PATH="$tmp/bin:$PATH" APP_SNAPSHOT="$tmp/shots"

table() { printf '#!/bin/sh\nprintf "%%s\\n" "%s"\n' "$1" >"$tmp/bin/ps"; chmod +x "$tmp/bin/ps"; }
app() { printf '#!/bin/sh\n%s\n' "$1" >"$tmp/bin/app"; chmod +x "$tmp/bin/app"; }
fails() { # <what stderr must say>
  if "$here/swift-snap.sh" "$tmp/bin/app" 2>"$tmp/err"; then echo "swift-snap.test: passed, wanted: $1" >&2; exit 1; fi
  grep -q "$1" "$tmp/err" || { cat "$tmp/err" >&2; exit 1; }
}

table "  42 /x/Basalt Lab.app/Contents/MacOS/Basalt Lab"
all='for n in 1 2 3 4 5 6 7 8; do touch "$APP_SNAPSHOT/$n.png"; done'
app "$all"
fails "already running"
[ ! -e "$tmp/shots/1.png" ]

table "  42 /x/Basalt Lab Tauri CEF.app/Contents/MacOS/Basalt Lab Tauri CEF"
"$here/swift-snap.sh" "$tmp/bin/app"
[ -e "$tmp/shots/8.png" ]

touch -t 200001010000 "$tmp"/shots/*.png
app 'exit 0'
fails "0 of 8 PNGs"
app 'touch "$APP_SNAPSHOT/1.png"'
fails "1 of 8 PNGs"
app "$all; echo 'TEST RUN not done after 302 s' >&2"
fails "not done after"
# The bundle branch: `open` drops the app's exit code and hands its stderr over in the --stderr file.
printf '#!/bin/sh\nfor a; do [ "${p:-}" = --stderr ] && err="$a"; p="$a"; done\n%s\necho "TEST RUN failed: no dataset" >"$err"\n' "$all" >"$tmp/bin/open"
chmod +x "$tmp/bin/open"
if "$here/swift-snap.sh" "$tmp/Lab.app/Contents/MacOS/Lab" 2>"$tmp/err"; then echo "swift-snap.test: passed with a failed lab" >&2; exit 1; fi
grep -q "TEST RUN failed: no dataset" "$tmp/err" || { cat "$tmp/err" >&2; exit 1; }
printf '#!/bin/sh\nexit 1\n' >"$tmp/bin/ps"; chmod +x "$tmp/bin/ps"
app 'touch "$APP_SNAPSHOT/b.png"'
if "$here/swift-snap.sh" "$tmp/bin/app" 2>/dev/null; then echo "swift-snap.test: passed with ps failing" >&2; exit 1; fi
[ ! -e "$tmp/shots/b.png" ]
echo "swift-snap.test: ok"
