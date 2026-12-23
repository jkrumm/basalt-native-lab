#!/usr/bin/env bash
# One session-probe run: an observation run (lock flag, occlusion, display-link rate, events, capture) and a
# hitches run (xctrace Animation Hitches over a probe with --stall). Writes <out>/summary.txt with the six
# result lines of docs/spikes/session.md. Never locks, unlocks or sleeps the display.
#   scripts/session-run.sh <bundle|bare> <observe-seconds> <out-dir> [--keep-trace]
# --keep-trace leaves <out-dir>/hitches.trace after its figures are read, and prints its path.
set -uo pipefail
# A probe takes the front, so it never runs beside another lane's GUI run: the whole run holds the Apple slot.
# Re-entrant: a caller that already holds it (labdrive under `make measure`) runs on.
[[ -n "${LAB_APPLE_SLOT:-}" ]] || exec "$(dirname "$0")/apple-slot" "$0" "$@"
mode=${1:?bundle|bare}
secs=${2:?observe seconds}
out=${3:?out dir}
keep=0
case "${4:-}" in
  "") ;;
  --keep-trace) keep=1 ;;
  *) echo "session-run: unknown argument $4" >&2; exit 2 ;;
esac
# shellcheck source=xctrace-scratch.sh
source "$(dirname "${BASH_SOURCE[0]}")/xctrace-scratch.sh"
dest=${SESSION_PROBE_HOME:-$HOME/.local/share/basalt-native-lab}
app=$dest/SessionProbe.app
mkdir -p "$out"
out=$(cd "$out" && pwd)   # open(1) starts the app elsewhere: every path handed to it is absolute
# The recording's scratch is the run's own (xctrace-scratch.sh): the exit removes it and the trace. A run killed outright
# leaves its scratch to a later recording's sweep, once that folder is over an hour old.
# Every probe this run starts logs under its directory (probe.log, stall.log), and xctrace leaves the probe it launched
# behind when the recording ends: stopped, parent 1. Matched by that path, so no other run's probe is ended.
reap_probe() {
  local pid
  for pid in $(ps -axo pid=,args= | RUN_LOGS="--log $out/" awk 'index($0, ENVIRON["RUN_LOGS"]) && $2 !~ /xctrace$/ { print $1 }'); do
    kill -KILL "$pid" 2>/dev/null
  done
}
cleanup() {
  reap_probe
  xct_drop
  if (( keep )) && [[ -e "$out/hitches.trace" ]]; then
    echo "session-run: kept trace: $out/hitches.trace" >&2
  else
    rm -rf "$out/hitches.trace"
  fi
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

case "$mode" in
  bundle) exe=$app/Contents/MacOS/SessionProbe ;;
  bare) exe=$dest/session-probe ;;
  *) echo "session-run: mode is bundle or bare" >&2; exit 2 ;;
esac
[ -x "$exe" ] || { echo "session-run: $exe missing, run make session-build" >&2; exit 2; }

launch() { # <log> <flags...>: runs the probe to its end
  local log=$1; shift
  if [ "$mode" = bundle ]; then
    open -n -W --stdout "$out/stdout.txt" --stderr "$out/stderr.txt" "$app" --args --log "$log" "$@"
  else
    "$exe" --log "$log" "$@" >"$out/stdout.txt" 2>"$out/stderr.txt"
  fi
}

observe=(--duration "$secs" --events --events-at 5 --capture --capture-at 12 --capture-secs 20)
launch "$out/probe.log" "${observe[@]}"

# Hitches: the probe stalls 40 ms every 60 frames for 30 s while xctrace records it.
record_hitches() { # one recording and its count in $hitches; fails when xctrace crashed or left no readable trace
  local rc
  reap_probe
  rm -rf "$out/hitches.trace" "$out/stall.log"
  xct_new
  DIRHELPER_USER_DIR_SUFFIX="$XCT_NAME" TMPDIR="$XCT_TMP/" xctrace record --template 'Animation Hitches' --time-limit 50s --no-prompt --output "$out/hitches.trace" \
    --launch -- "$exe" --log "$out/stall.log" --stall --stall-secs 30 --duration 34 >"$out/xctrace.txt" 2>&1
  rc=$?
  hitches=$(DIRHELPER_USER_DIR_SUFFIX="$XCT_NAME" TMPDIR="$XCT_TMP/" python3 -I "$(dirname "$0")/session-hitches.py" "$out/hitches.trace" "$out/stall.log" 2>"$out/hitches-err.txt") && (( rc < 128 ))
}
# xctrace segfaults now and then while recording: one more try.
if ! record_hitches; then
  echo "session-run: the hitches recording failed, recording once more" >&2
  xct_drop
  record_hitches || hitches="hitches=none/0 error=see_xctrace.txt_and_hitches-err.txt"
fi

{
  grep -E '^(locked|occlusion|displaylink_hz|events|capture)=' "$out/probe.log" 2>/dev/null
  echo "$hitches"
} | tee "$out/summary.txt"
