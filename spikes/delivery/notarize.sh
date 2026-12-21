#!/usr/bin/env bash
# notarize.sh submit <zip> <statedir> | poll <statedir>
# submit runs inside the Apple slot: upload only, no --wait. poll runs outside it: `notarytool info` until a verdict.
# State files in <statedir>: id, submit_start, submit_end (epoch seconds), verdict, verdict_end.
# Seconds recorded: upload_s = submit_end - submit_start, queue_s = verdict_end - submit_end (as seen by the poll),
# notarize_s = verdict_end - submit_start.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib.sh
source "$here/lib.sh"

mode="${1:?usage: notarize.sh submit <zip> <statedir> | poll <statedir>}"
case "$mode" in
  submit) zip="${2:?zip}" state="${3:?statedir}" ;;
  poll) state="${2:?statedir}" ;;
  *) echo "unknown mode $mode" >&2; exit 2 ;;
esac
mkdir -p "$state"
load_notary_credentials
trap 'rm -f "$ASC_KEY_FILE"' EXIT
auth=(--key "$ASC_KEY_FILE" --key-id "$ASC_KEY_ID" --issuer "$ASC_ISSUER_ID")

if [[ "$mode" == submit ]]; then
  date +%s >"$state/submit_start"
  json="$(xcrun notarytool submit "$zip" "${auth[@]}" --output-format json)"
  date +%s >"$state/submit_end"
  jq -er .id <<<"$json" >"$state/id"
  echo "submitted id=$(cat "$state/id") upload_s=$(( $(cat "$state/submit_end") - $(cat "$state/submit_start") ))"
  exit 0
fi

id="$(cat "$state/id")"
interval="${NOTARY_POLL_SECONDS:-20}"
limit="${NOTARY_POLL_LIMIT:-14400}"
started="$(date +%s)"
while :; do
  status="$(xcrun notarytool info "$id" "${auth[@]}" --output-format json | jq -r .status)"
  echo "$(date -u +%FT%TZ) status=$status"
  case "$status" in
    Accepted | Invalid | Rejected)
      date +%s >"$state/verdict_end"
      echo "$status" >"$state/verdict"
      [[ "$status" == Accepted ]] || xcrun notarytool log "$id" "${auth[@]}" >"$state/log.json" 2>&1 || true
      s="$(cat "$state/submit_start")"; e="$(cat "$state/submit_end")"; v="$(cat "$state/verdict_end")"
      echo "verdict=$status upload_s=$(( e - s )) queue_s=$(( v - e )) notarize_s=$(( v - s ))"
      exit 0 ;;
  esac
  (( $(date +%s) - started < limit )) || { echo "poll limit reached, still $status" >&2; exit 3; }
  sleep "$interval"
done
