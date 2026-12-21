#!/usr/bin/env bash
# Doctor report for the dev host's GUI session: one 4 s probe run, never fails the doctor.
dest=${SESSION_PROBE_HOME:-$HOME/.local/share/basalt-native-lab}
app=$dest/SessionProbe.app
if [ ! -d "$app" ]; then echo "session: probe not built (make session-build)"; exit 0; fi
log=$(mktemp "${TMPDIR:-/tmp}/session-doctor.XXXXXX")
open -n -W "$app" --args --once --log "$log" >/dev/null 2>&1
grants=$(grep '^# grants' "$log" | sed 's/^# grants //')
state=$(grep -E '^(locked|occlusion|displaylink_hz)=' "$log" | tr '\n' ' ')
echo "session: $state| $grants (make session-check for the gate)"
rm -f "$log"
exit 0
