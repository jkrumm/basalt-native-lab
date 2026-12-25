#!/usr/bin/env bash
# kpi-change.sh <arm id> [--campaign C]: the change-cost cell (PROTOCOL.md section 2) from the record of the arm's directory,
# results/change/<dir>.json (spec/change.md). Prints "<files> <lines> <minutes>"; --campaign records the lines as the value,
# with those three as samples. An arm directory without a record is "not run". Test seam: KPI_CHANGE_DIR.
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=kpi-lib.sh
source "$root/scripts/kpi-lib.sh"

arm="" campaign=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --campaign) campaign="${2:?}"; shift 2 ;;
    -*) echo "usage: kpi-change.sh <arm> [--campaign C]" >&2; exit 2 ;;
    *) arm="$1"; shift ;;
  esac
done
[[ -n "$arm" ]] || { echo "usage: kpi-change.sh <arm> [--campaign C]" >&2; exit 2; }

dir="$("$root/scripts/arms.sh" dir "$arm")"
record="${KPI_CHANGE_DIR:-$root/results/change}/${dir%%/*}.json"
if [[ ! -f "$record" ]]; then
  echo "kpi-change: no results/change/${dir%%/*}.json" >&2
  kpi_mark "$campaign" "$arm" change-cost "no results/change/${dir%%/*}.json"
  exit 0
fi
figures="$(jq -er '[.files, .lines, .minutes] | if all(type == "number") then map(tostring) | join(" ") else false end' "$record")" ||
  { echo "kpi-change: $record lacks files, lines or minutes" >&2; exit 1; }
echo "$figures"
[[ -n "$campaign" ]] || exit 0
read -r files lines minutes <<<"$figures"
kpi_record "$campaign" "$arm" change-cost lines "$lines" "[$files,$lines,$minutes]"
