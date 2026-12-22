#!/usr/bin/env bash
# One session-probe run: an observation run (lock flag, occlusion, display-link rate, events, capture) and a
# hitches run (xctrace Animation Hitches over a probe with --stall). Writes <out>/summary.txt with the six
# result lines of docs/spikes/session.md. Never locks, unlocks or sleeps the display.
#   scripts/session-run.sh <bundle|bare> <observe-seconds> <out-dir>
set -uo pipefail
mode=${1:?bundle|bare}
secs=${2:?observe seconds}
out=${3:?out dir}
dest=${SESSION_PROBE_HOME:-$HOME/.local/share/basalt-native-lab}
app=$dest/SessionProbe.app
mkdir -p "$out"
out=$(cd "$out" && pwd)   # open(1) starts the app elsewhere: every path handed to it is absolute
scratch="$out/xctrace-tmp"
# The recording's scratch is the run's own: TMPDIR points at it, and the exit removes it with the trace, killed or not.
# xctrace leaves the probe it launched behind when the recording ends: stopped, parent 1. Matched by this run's own log path
# (xctrace's launch line carries the path too, but it has ended by now), so no other run's probe is ended.
reap_probe() {
  local pid
  for pid in $(ps -axo pid=,args= | PROBE_LOG="--log $out/stall.log" awk 'index($0, ENVIRON["PROBE_LOG"]) && $2 !~ /xctrace$/ { print $1 }'); do
    kill -KILL "$pid" 2>/dev/null
  done
}
cleanup() { reap_probe; rm -rf "$out/hitches.trace" "$scratch"; }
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
rm -rf "$out/hitches.trace"
mkdir -p "$scratch"
TMPDIR="$scratch" xctrace record --template 'Animation Hitches' --time-limit 50s --no-prompt --output "$out/hitches.trace" \
  --launch -- "$exe" --log "$out/stall.log" --stall --stall-secs 30 --duration 34 >"$out/xctrace.txt" 2>&1
hitches=$(python3 -I "$(dirname "$0")/session-hitches.py" "$out/hitches.trace" "$out/stall.log" 2>"$out/hitches-err.txt" || echo "hitches=none/0 error=see_hitches-err.txt")

{
  grep -E '^(locked|occlusion|displaylink_hz|events|capture)=' "$out/probe.log" 2>/dev/null
  echo "$hitches"
} | tee "$out/summary.txt"
