#!/usr/bin/env bash
# swift-snap.sh <LabMac executable>: the Mac snapshot run of `make swift-snap`, inside the Apple slot. Writes the PNGs into
# APP_SNAPSHOT. A second LabMac gets no window (the run hangs or exits 0 with nothing), so one already running fails it, and
# so does a run that wrote no PNG.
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
touch "$tmp/start"
LAB_DB="$tmp/lab.db" "$exe"
if [[ -z "$(find "$APP_SNAPSHOT" -maxdepth 1 -name '*.png' -newer "$tmp/start" 2>/dev/null)" ]]; then
  echo "swift-snap: the app ended without writing a PNG into $APP_SNAPSHOT" >&2
  exit 1
fi
