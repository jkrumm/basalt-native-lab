#!/usr/bin/env bash
# Doctor report for the dev host's GUI session: one 4 s probe run, never fails the doctor.
# The probe takes the front, so it runs only when the Apple slot is free now: a doctor never waits for it, and never
# takes the front from another run's GUI lane.
dest=${SESSION_PROBE_HOME:-$HOME/.local/share/basalt-native-lab}
app=$dest/SessionProbe.app
if [ ! -d "$app" ]; then echo "session: probe not built (make session-build)"; exit 0; fi
log=$(mktemp "${TMPDIR:-/tmp}/session-doctor.XXXXXX")
APPLE_LOCK_WAIT=0 FACTORY_SLOT_WAIT_MS=0 "$(dirname "${BASH_SOURCE[0]}")/../apple-slot" open -n -W "$app" --args --once --log "$log" >/dev/null 2>&1
rc=$?
if (( rc == 2 || rc == 75 )); then
  why="the Apple slot is taken"
  (( rc == 75 )) || why="no APPLE_LOCK path, see scripts/apple-slot"
  echo "session: probe skipped, $why"
  rm -f "$log"
  exit 0
fi
grants=$(grep '^# grants' "$log" | sed 's/^# grants //')
state=$(grep -E '^(locked|occlusion|displaylink_hz)=' "$log" | tr '\n' ' ')
echo "session: $state| $grants (make session-check for the gate)"
rm -f "$log"
exit 0
