#!/usr/bin/env bash
# ios-device.sh <udid|id|product|status>: the paired physical iPhone the lab's device steps use, resolved at run time.
#   udid      the UDID (what xcodebuild and xctrace take as a destination)
#   id        the CoreDevice identifier (what devicectl prints)
#   product   the hardware model string, e.g. iPhone15,4
#   status    "reachable" (exit 0), or "away: <reason>" (exit 1)
# The same predicate as device_id in scripts/lab-device.sh, which returns the CoreDevice identifier only. Reachable means paired and not "unavailable": an idle tunnel ("disconnected") comes up on first use. Exit 1 with the reason on
# stderr when none or several qualify. BASALT_LAB_DEVICE_ID (a UDID, identifier or name) picks one of several.
# LAB_DEVICES_JSON=<file> reads a saved `devicectl list devices --json-output` instead of asking (the hermetic tests).
set -euo pipefail

verb="${1:-}"
case "$verb" in udid | id | product | status) ;; *)
  echo "usage: ios-device.sh udid|id|product|status" >&2
  exit 2
  ;;
esac

json="${LAB_DEVICES_JSON:-}"
if [[ -z "$json" ]]; then
  json="$(mktemp "${TMPDIR:-/tmp}/ios-device.XXXXXX")"
  trap 'rm -f "$json"' EXIT
  xcrun devicectl list devices --json-output "$json" >/dev/null 2>&1 || true
fi

pick="${BASALT_LAB_DEVICE_ID:-}"
rows="$(jq -c --arg pick "$pick" '[.result.devices[]?
  | select(.hardwareProperties.reality == "physical" and .hardwareProperties.platform == "iOS")
  | select(.connectionProperties.pairingState == "paired" and .connectionProperties.tunnelState != "unavailable")
  | select($pick == "" or .identifier == $pick or .hardwareProperties.udid == $pick or .deviceProperties.name == $pick)
  | {id: .identifier, udid: .hardwareProperties.udid, product: .hardwareProperties.productType}]' "$json" 2>/dev/null || true)"
count="$(jq 'length' <<<"${rows:-[]}" 2>/dev/null || echo 0)"

away() {
  if [[ "$verb" == status ]]; then echo "away: $1"; else echo "ios-device: $1" >&2; fi
  exit 1
}

if [[ "$count" == 0 ]]; then
  if [[ -n "$pick" ]]; then away "BASALT_LAB_DEVICE_ID names no paired iPhone that is reachable (xcrun devicectl list devices)"; fi
  away "no paired iPhone is reachable (xcrun devicectl list devices shows none that is paired and not unavailable)"
fi
if [[ "$count" != 1 ]]; then away "$count reachable paired iPhones; set BASALT_LAB_DEVICE_ID=<udid>"; fi

case "$verb" in
  status) echo reachable ;;
  udid) jq -r '.[0].udid' <<<"$rows" ;;
  id) jq -r '.[0].id' <<<"$rows" ;;
  product) jq -r '.[0].product' <<<"$rows" ;;
esac
