#!/usr/bin/env bash
# swift-snap.sh <LabMac executable>: the Mac snapshot run of `make swift-snap`, inside the Apple slot. Writes the PNGs into
# APP_SNAPSHOT. A second LabMac gets no window (the run hangs or exits 0 with nothing), so one already running fails it, and
# so does a run that did not write all 8 PNGs.
set -eu

exe="${1:?usage: swift-snap.sh <LabMac executable>}"
: "${APP_SNAPSHOT:?swift-snap: APP_SNAPSHOT=<dir> is required}"

# The executable path, not the command line: a prompt or an editor that only names the app must not count.
procs="$(ps -axo pid=,comm=)" # its own line: a failing ps fails the run instead of reading as "none running"
running="$(grep '/Basalt Lab\.app/Contents/MacOS/Basalt Lab$' <<<"$procs" || true)"
if [[ -n "$running" ]]; then
  printf 'swift-snap: LabMac is already running, quit it or wait for its run to end (pid, app):\n%s\n' "$running" >&2
  exit 1
fi

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$APP_SNAPSHOT"
APP_SNAPSHOT="$(cd "$APP_SNAPSHOT" && pwd)"
touch "$tmp/start"
# A bundle goes through LaunchServices: a binary run straight from an agent's shell may get no window and never end.
# `open` drops the app's exit code, so the PNGs below are the verdict.
if [[ "$exe" == *.app/Contents/MacOS/* ]]; then
  stress=""
  if [[ -n "${APP_STRESS:-}" ]]; then stress="--env APP_STRESS=$APP_STRESS"; fi
  open -n -W --env APP_SNAPSHOT="$APP_SNAPSHOT" --env LAB_DB="$tmp/lab.db" $stress --stderr "$tmp/err" "${exe%/Contents/MacOS/*}"
else
  LAB_DB="$tmp/lab.db" "$exe" 2>"$tmp/err" || { cat "$tmp/err" >&2; exit 1; }
fi
cat "$tmp/err" >&2 2>/dev/null || true
# A stall after the snapshot, or a lab that failed to open, leaves all 8 PNGs, so the app's own words are the verdict there.
if grep -qE '^TEST RUN (not done|failed)' "$tmp/err" 2>/dev/null; then exit 1; fi
# Four screens in light and dark: a run that stopped half way fails too.
written="$(find "$APP_SNAPSHOT" -maxdepth 1 -name '*.png' -newer "$tmp/start" | wc -l | tr -d ' ')"
if [[ "$written" != 8 ]]; then
  echo "swift-snap: the app ended with $written of 8 PNGs in $APP_SNAPSHOT" >&2
  exit 1
fi
