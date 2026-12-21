#!/usr/bin/env bash
# Hermetic checks of the iPhone runner's host side: phone resolution from a saved device list, the hitch counter on exported
# tables, and the phone lane's pending path. Nothing here touches a phone, Apple or the network.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$here/../../.." && pwd)"
cd "$root"
tmp="$(mktemp -d "${TMPDIR:-/tmp}/lab-runner-test.XXXXXX")"
trap 'rm -rf "$tmp"' EXIT

fail() { echo "runner.test: $*" >&2; exit 1; }
expect_eq() { [[ "$1" == "$2" ]] || fail "$3: got '$1', want '$2'"; }

device() { # <file> <udid> <pairing> <tunnel> <reality>
  jq -n --arg udid "$2" --arg pair "$3" --arg tunnel "$4" --arg reality "$5" \
    '{result: {devices: [{identifier: "00000000-0000-0000-0000-000000000001",
      hardwareProperties: {udid: $udid, platform: "iOS", productType: "iPhone15,4", reality: $reality},
      connectionProperties: {pairingState: $pair, tunnelState: $tunnel}, deviceProperties: {name: "phone"}}]}}' >"$1"
}

dev="$here/../../../scripts/ios-device.sh"
device "$tmp/ok.json" UDID-1 paired disconnected physical
device "$tmp/connected.json" UDID-1 paired connected physical
device "$tmp/unavailable.json" UDID-1 paired unavailable physical
device "$tmp/unpaired.json" UDID-1 unpaired disconnected physical
device "$tmp/sim.json" UDID-1 paired connected simulated
expect_eq "$(LAB_DEVICES_JSON="$tmp/ok.json" "$dev" udid)" UDID-1 "a paired phone with an idle tunnel"
expect_eq "$(LAB_DEVICES_JSON="$tmp/connected.json" "$dev" status)" reachable "a connected phone"
expect_eq "$(LAB_DEVICES_JSON="$tmp/ok.json" "$dev" product)" iPhone15,4 "product"
for f in unavailable unpaired sim; do
  out="$(LAB_DEVICES_JSON="$tmp/$f.json" "$dev" status || true)"
  [[ "$out" == away:* ]] || fail "$f should be away, got '$out'"
  if LAB_DEVICES_JSON="$tmp/$f.json" "$dev" udid >/dev/null 2>&1; then fail "udid resolved a $f phone"; fi
done
[[ "$(LAB_DEVICES_JSON="$tmp/ok.json" BASALT_LAB_DEVICE_ID=other "$dev" status || true)" == away:* ]] || fail "a pick that matches nothing is away"

# hitches.py: ticks of 1 ns, so the trace epoch is 100000 ms and the window 101000..103000 ms is 1000..3000 ms into the trace.
cat >"$tmp/info.xml" <<'XML'
<trace-query-result><row><mach-continuous-time id="1">100000000000</mach-continuous-time><mach-timebase-info-field id="2">1</mach-timebase-info-field><mach-timebase-info-field id="3">1</mach-timebase-info-field></row></trace-query-result>
XML
cat >"$tmp/hitches.xml" <<'XML'
<trace-query-result><node>
<row><start-time id="1">1500000000</start-time><duration id="2">40000000</duration></row>
<row><start-time id="3">1550000000</start-time><duration id="4">30000000</duration></row>
<row><start-time id="5">2500000000</start-time><duration ref="2"/></row>
<row><start-time id="6">5000000000</start-time><duration id="7">50000000</duration></row>
</node></trace-query-result>
XML
cat >"$tmp/hitches-proc.xml" <<'XML'
<trace-query-result><node>
<row><start-time id="1">1500000000</start-time><duration id="2">40000000</duration><sentinel/></row>
<row><start-time ref="1"/><duration ref="2"/><process id="7" fmt="Demo (35)"><pid id="8">35</pid></process></row>
<row><start-time id="3">2500000000</start-time><duration id="4">16000000</duration><process id="9" fmt="Other (36)"><pid id="10">36</pid></process></row>
</node></trace-query-result>
XML
echo '{"marks":{"scroll-start":101000,"scroll-end":103000},"ops":[{"t0_ms":100500,"t1_ms":104000}]}' >"$tmp/ops.json"
python3 -I "$here/hitches.py" --info-xml "$tmp/info.xml" --table-xml "$tmp/hitches.xml" --ops "$tmp/ops.json" --out "$tmp/h.json" >/dev/null
expect_eq "$(jq -c '[.rows, .events, (.hitch_ms | floor), (.window_s | floor), (.ratio | floor)]' "$tmp/h.json")" "[3,2,110,2,55]" "hitch counts in the scroll window"
python3 -I "$here/hitches.py" --info-xml "$tmp/info.xml" --table-xml "$tmp/hitches-proc.xml" --process Demo --ops "$tmp/ops.json" --out "$tmp/h3.json" >/dev/null
expect_eq "$(jq -c '[.rows, .events]' "$tmp/h3.json")" "[1,1]" "the rows of one process, ref start times resolved"
echo '{"marks":{},"ops":[{"t0_ms":100500,"t1_ms":104000},{"t0_ms":104000,"t1_ms":106000}]}' >"$tmp/ops-nomarks.json"
python3 -I "$here/hitches.py" --info-xml "$tmp/info.xml" --table-xml "$tmp/hitches.xml" --ops "$tmp/ops-nomarks.json" --out "$tmp/h2.json" >/dev/null
expect_eq "$(jq -c '[.rows, .window_s]' "$tmp/h2.json")" "[4,5.5]" "without marks the window is the first op to the last"

# The phone lane with the phone away: every cell pending (none here: no arm), the lane file says so, exit 0.
if LAB_DEVICES_JSON="$tmp/unavailable.json" "$here/measure.sh" --campaign testlane --arms none --results "$tmp/results" >"$tmp/measure.out" 2>&1; then :; else
  cat "$tmp/measure.out" >&2
  fail "measure with the phone away must exit 0"
fi
grep -q 'pending' "$tmp/measure.out" || fail "measure did not say pending: $(cat "$tmp/measure.out")"
expect_eq "$(jq -r .status "$tmp/results/testlane/phone/lane.json")" pending "lane status"
[[ -n "$(jq -r .reason "$tmp/results/testlane/phone/lane.json")" ]] || fail "lane.json has no reason"
echo "runner.test: ok"
