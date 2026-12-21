#!/usr/bin/env bash
# make measure: one lane of a campaign over the Mac arms, inside the Apple slot (nothing else builds while it measures).
#   scripts/measure.sh <agent|owner> <all|id,id> <campaign tag> [rounds]
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
lane="${1:-}" arms="${2:-}" campaign="${3:-}" rounds="${4:-20}"
case "$lane" in
  agent | owner) ;;
  *) echo "measure: LANE=agent or LANE=owner" >&2; exit 2 ;;
esac
[[ -n "$arms" && -n "$campaign" ]] || { echo "measure: ARMS=<all|id,id> and CAMPAIGN=<tag> are required" >&2; exit 2; }

"$root/scripts/labdrive-build.sh"
# The build has just loaded the host; the load gate looks at the 10 s before a run.
sleep "${MEASURE_COOLDOWN:-30}"
exec "${BASALT_LAB_HOME:-$HOME/BasaltLab}/bin/labdrive" campaign --root "$root" --lane "$lane" --arms "$arms" --campaign "$campaign" --rounds "$rounds"
