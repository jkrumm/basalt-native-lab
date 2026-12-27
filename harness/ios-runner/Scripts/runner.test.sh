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

# A hello twin's cut is labdrive's Scenario.floor: a named place ends it, a watched one too.
printf 'hello_of = "x"\n' >"$tmp/hello.toml"
printf '%s' '{"id":"s99","steps":[{"op":"launch","screen":"photos"},{"op":"wait_ready"},{"op":"type","text":"a","watch":"board.card"},{"op":"settle","seconds":1}]}' >"$tmp/floor.json"
expect_eq "$(python3 -I "$(dirname "${BASH_SOURCE[0]}")/translate.py" "$tmp/floor.json" "$tmp/hello.toml" | jq -c '[.ops[].op]')" '["wait_ready"]' "the floor of a hello twin"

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
# Every shared scenario translates to runner ops with a fixture arm that places all the targets; an arm without
# photos.cell is told which target is missing (exit 3).
cat >"$tmp/arm.toml" <<'TOML'
id = "fix-ios"
platform = "ios"
bundle_id = "com.example.demo"

[targets]
nav.photos = [0.1, 0.95]
nav.board = [0.35, 0.95]
nav.reader = [0.6, 0.95]
nav.theme = [0.85, 0.95]
photos.grid = [0.0, 0.1, 1.0, 0.8]
photos.cell = [0.15, 0.2]
viewer.image = [0.0, 0.2, 1.0, 0.6]
viewer.filmstrip.start = [0.1, 0.9]
viewer.filmstrip.end = [0.9, 0.9]
board.card = [0.05, 0.2, 0.4, 0.1]
board.column2 = [0.5, 0.2, 0.4, 0.6]
reader.body = [0.05, 0.1, 0.9, 0.8]
reader.paragraph.start = [0.1, 0.5]
reader.paragraph.end = [0.8, 0.6]
theme.scheme.light = [0.2, 0.2]
theme.scheme.dark = [0.4, 0.2]
theme.contrast.on = [0.2, 0.3]
theme.contrast.off = [0.4, 0.3]
theme.accent.1 = [0.2, 0.4]
theme.accent.2 = [0.4, 0.4]
theme.glass.on = [0.2, 0.5]
theme.glass.solid = [0.4, 0.5]
TOML
translated=0
for f in spec/scenarios/*.json; do
  python3 -I "$here/translate.py" "$f" "$tmp/arm.toml" >"$tmp/t-$(basename "$f")" || fail "$f did not translate"
  translated=$((translated + 1))
done
expect_eq "$translated" 12 "shared scenarios translated"
expect_eq "$(jq -c .launch "$tmp/t-s01-cold-launch.json")" '{"reset":true,"goto":"photos"}' "reset and launch"
expect_eq "$(jq -c '[.ops[].op]' "$tmp/t-s04-fling.json")" '["wait_ready","wait","mark","wheel","mark"]' "a wheel between its marks"
expect_eq "$(jq -c '[.ops[] | select(.op == "wheel") | .seconds, .velocity, .floor, .pulse_s]' "$tmp/t-s04-fling.json")" '[20,6000,1200,2]' "the fling's pulse"
for f in s05-full-pass s11-reader; do
  expect_eq "$(jq -c '[.ops[] | select(.until == "end") | .seconds] | unique' "$tmp/t-$f.json")" '[1500]' "$f: a finger gets longer to the end"
done
expect_eq "$(jq -c '[.ops[] | select(.op == "key") | [.key, .modifiers]]' "$tmp/t-s09-type-title.json")" '[["a",["cmd"]],["return",null]]' "key steps"
expect_eq "$(jq -c '[.ops[] | select(.op == "key") | [.key, .expect]]' "$tmp/t-s10-palette.json")" '[["k",null],["return","dismiss"]]' "the pick has to close the sheet"
{ echo 'text_return = true'; cat "$tmp/arm.toml"; } >"$tmp/arm-text.toml"
expect_eq "$(python3 -I "$here/translate.py" "$here/../../../spec/scenarios/s09-type-title.json" "$tmp/arm-text.toml" | jq -c '[.ops[] | select(.op == "key") | [.key, .via]]')" '[["a",null],["return","text"]]' "text_return types a bare return only"

# The phone lane itself, in a copy of the tree with one arm that lacks photos.cell and stand-ins for the runner and the sampler.
tree="$tmp/tree"
mkdir -p "$tree/harness/ios-runner/Scripts" "$tree/scripts" "$tree/spec" "$tree/arms/fix"
cp "$here/measure.sh" "$here/translate.py" "$tree/harness/ios-runner/Scripts/"
cp "$here/../frames.json" "$tree/harness/ios-runner/"
cp scripts/arms.sh scripts/lab-env.sh scripts/ios-device.sh scripts/lab-device.sh "$tree/scripts/"
cp -R spec/scenarios "$tree/spec/"
grep -v '^photos.cell' "$tmp/arm.toml" >"$tree/arms/fix/arm-ios.toml"
printf '#!/usr/bin/env bash\nexit 0\n' >"$tree/harness/ios-runner/Scripts/run.sh"
cat >"$tmp/sampler" <<'SH'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"$SAMPLED"
if [[ "$1" == gates && -n "${RED_GATE:-}" ]]; then echo "gate load failed: a busy host" >&2; exit "$RED_GATE"; fi
SH
chmod +x "$tree/harness/ios-runner/Scripts/run.sh" "$tmp/sampler"
# The lane compares what the phone holds with the tree: a repository, the phone's app list and the deploy's record.
mkdir -p "$tree/core" "$tree/tokens" "$tmp/state/basalt-lab"
echo one >"$tree/core/a"
tgit() { git -C "$tree" -c user.name=t -c user.email=t@example.com -c commit.gpgsign=false -c core.hooksPath=/dev/null "$@"; }
tgit init --quiet
tgit add -A
tgit commit --quiet -m one
installed() { # <version> <labsha>: the phone holds the fixture at that version, installed from that commit
  printf '{"result":{"apps":[{"bundleIdentifier":"com.example.demo","version":"%s"}]}}\n' "$1" >"$tmp/phone-apps.json"
  printf '{"arm":"fix-ios","version":"%s","result":"installed","labsha":"%s"}\n' "$1" "$2" >"$tmp/state/basalt-lab/deploy-ios.jsonl"
}
installed 0.1.1 "$(tgit rev-parse --short HEAD)"
export LAB_IOS_APPS_JSON="$tmp/phone-apps.json" XDG_STATE_HOME="$tmp/state"
SAMPLED="$tmp/sampled" SAMPLER="$tmp/sampler" LAB_DEVICES_JSON="$tmp/ok.json" \
  "$tree/harness/ios-runner/Scripts/measure.sh" --campaign testlane --arms fix-ios --rounds 1 --results "$tmp/tree-results" >"$tmp/tree.log" 2>&1 \
  || { cat "$tmp/tree.log" >&2; fail "measure with an unplaced target must exit 0"; }
grep -q -- '--kpi cold-start .*--status pending --reason scenario s01 needs target photos.cell, which fix/arm-ios.toml does not place' "$tmp/sampled" \
  || fail "s01 is not pending with its target named: $(grep -- '--kpi cold-start' "$tmp/sampled")"

# The memory cells come from the port's footprint: the last sample before the last op ended, the peak for mem-10k, this
# round's idle-mem subtracted for mem-retained. The stand-in runner leaves the same files for every scenario.
cat >"$tree/harness/ios-runner/Scripts/run.sh" <<'SH'
#!/usr/bin/env bash
[[ "$1" == play ]] || exit 0
while [[ $# -gt 0 ]]; do [[ "$1" == --out ]] && out="$2"; shift; done
mkdir -p "$out"
echo '{"launch_ms":[1000,1500],"ops":[{"t0_ms":1500,"t1_ms":2000},{"t0_ms":2000,"t1_ms":9000}]}' >"$out/ops.json"
printf '{"t":%s,"mib":%s}\n' 500 999 2000 100 5000 180.5 8500 120.3 9500 999 >"$out/lab-footprint.jsonl"
SH
cp "$tmp/arm.toml" "$tree/arms/fix/arm-ios.toml"
: >"$tmp/sampled"
SAMPLED="$tmp/sampled" SAMPLER="$tmp/sampler" LAB_DEVICES_JSON="$tmp/ok.json" \
  "$tree/harness/ios-runner/Scripts/measure.sh" --campaign testlane --arms fix-ios --rounds 1 --results "$tmp/mem-results" >"$tmp/mem.log" 2>&1 \
  || { cat "$tmp/mem.log" >&2; fail "measure with a footprint file must exit 0"; }
recorded() { grep -- "^record .*--kpi $1 .*--samples" "$tmp/sampled" | sed 's/.*--samples //'; }
expect_eq "$(recorded idle-mem)" "[120.3]" "idle-mem from the footprint"
expect_eq "$(recorded mem-10k)" "[120.3,180.5] --value 120.3" "mem-10k with its peak"
expect_eq "$(recorded mem-retained)" "[0]" "mem-retained is footprint minus idle-mem"

# The timing cells come from the port's stamps and the runner's op times.
cat >"$tree/harness/ios-runner/Scripts/run.sh" <<'SH'
#!/usr/bin/env bash
[[ "$1" == play ]] || exit 0
while [[ $# -gt 0 ]]; do [[ "$1" == --out ]] && out="$2"; shift; done
mkdir -p "$out/lab"
echo '{"launch_ms":[900,1500],"ops":[{"op":"tap","t0_ms":2000,"t1_ms":2100},{"op":"type","t0_ms":3000,"t1_ms":3400,"keys":[3000,3200]}]}' >"$out/ops.json"
printf '{"signpost":"%s","t":%s}\n' exec 1000 lab.ready 1400 lab.presented 2050 lab.presented 3030 lab.presented 3240 >"$out/lab/results.jsonl"
SH
cp "$tmp/arm.toml" "$tree/arms/fix/arm-ios.toml"
: >"$tmp/sampled"
SAMPLED="$tmp/sampled" SAMPLER="$tmp/sampler" LAB_DEVICES_JSON="$tmp/ok.json" \
  "$tree/harness/ios-runner/Scripts/measure.sh" --campaign testlane --arms fix-ios --rounds 1 --results "$tmp/stamp-results" >"$tmp/stamp.log" 2>&1 \
  || { cat "$tmp/stamp.log" >&2; fail "measure with port stamps must exit 0"; }
stamped() { grep -- "^record .*--kpi $1 .*--samples" "$tmp/sampled" | sed 's/.*--samples \([^ ]*\).*/\1/' | head -n 1; }
expect_eq "$(stamped cold-start)" "[400]" "cold-start is lab.ready minus exec"
expect_eq "$(stamped tti)" "[650]" "tti is the first presented after the tap minus lab.ready"
expect_eq "$(stamped key-to-screen)" "[30,40]" "key-to-screen per typed key"

# The frames pass: the arm's own Theme targets set the scheme, then each screen is snapped under the Mac frame's name.
for scheme in light dark; do
  sed "s/SCHEME/$scheme/g" harness/ios-runner/frames.json >"$tmp/frames-$scheme.json"
  python3 -I "$here/translate.py" "$tmp/frames-$scheme.json" "$tmp/arm.toml" >"$tmp/t-$scheme.json" || fail "frames.json did not translate"
  expect_eq "$(jq -c '[.launch.goto, ([.ops[] | select(.op == "snap") | .name])]' "$tmp/t-$scheme.json")" \
    "[\"theme\",[\"theme-$scheme\",\"photos-$scheme\",\"board-$scheme\",\"reader-$scheme\"]]" "the $scheme snap names, from a launch on Theme"
done
expect_eq "$(jq -s -c '[.[].ops[] | select(.op == "tap" and .y == 0.2) | .x]' "$tmp/t-light.json" "$tmp/t-dark.json")" "[0.2,0.4]" "the scheme by the theme targets"

# A stand-in runner that snaps what the scenario names and leaves a footprint for every other play.
cat >"$tree/harness/ios-runner/Scripts/run.sh" <<'SH'
#!/usr/bin/env bash
[[ "$1" == play ]] || exit 0
while [[ $# -gt 0 ]]; do case "$1" in --out) out="$2" ;; --scenario) scenario="$2" ;; esac; shift; done
rm -rf "$out"; mkdir -p "$out/frames"
jq -r '.ops[] | select(.op == "snap") | .name' "$scenario" | while read -r n; do
  if [[ -n "${SAME_SCHEME:-}" ]]; then echo x >"$out/frames/$n.png"; else echo "$n" >"$out/frames/$n.png"; fi
done
jq -r '.id' "$scenario" >>"$PLAYED"
if [[ -n "${SHORT_PASS:-}" && "$(jq -r .id "$scenario")" == s05 ]]; then
  echo "run.sh: wheel: the end was not reached within 1500 s" >&2; exit 5
fi
kind=wait
[[ "$(jq -r .id "$scenario")" != s03 ]] || kind=cpu
echo '{"launch_ms":[1000,1500],"ops":[{"op":"'"$kind"'","t0_ms":1500,"t1_ms":9000}]}' >"$out/ops.json"
# As xcresulttool writes the metrics of a run (XCTCPUMetric), cut to the fields read and one it must skip.
[[ "$kind" != cpu ]] || echo '[{"testRuns":[{"metrics":[{"identifier":"com.apple.dt.XCTMetric_CPU-com.example.demo.cycles","unitOfMeasurement":"kC","measurements":[74858]},{"identifier":"com.apple.dt.XCTMetric_CPU-com.example.demo.time","unitOfMeasurement":"s","measurements":[0.75]}]}]}]' >"$out/metrics.json"
echo '{"t":8500,"mib":120}' >"$out/lab-footprint.jsonl"
SH
lane() { # <name> [<arm>]: one round, the log in $tmp/<name>.log, the sampler's calls in $tmp/sampled
  : >"$tmp/sampled"; : >"$tmp/played"
  PLAYED="$tmp/played" SAMPLED="$tmp/sampled" SAMPLER="$tmp/sampler" LAB_DEVICES_JSON="$tmp/ok.json" LAB_GATE_PAUSE=0 \
    "$tree/harness/ios-runner/Scripts/measure.sh" --campaign "${TAG:-testlane}" --arms "${2:-fix-ios}" --rounds 1 --results "$tmp/$1-results" >"$tmp/$1.log" 2>&1 \
    || { cat "$tmp/$1.log" >&2; fail "measure ($1) must exit 0"; }
}
lane frames
expect_eq "$(cd "$tmp/frames-results/testlane/frames/phone/fix-ios" && echo *.png)" \
  "board-dark.png board-light.png photos-dark.png photos-light.png reader-dark.png reader-light.png theme-dark.png theme-light.png" "the frames, named as the Mac's"
expect_eq "$(sed -n 's/^record .*--kpi idle-cpu .*--unit % --samples \([^ ]*\).*/\1/p' "$tmp/sampled")" "[10]" "idle-cpu is CPU time over the wait, percent of one core"
expect_eq "$(jq -c '[.ops[] | select(.op == "cpu" or .op == "wait") | [.op, .ms]]' "$tmp/t-s03-idle.json")" '[["wait",10000],["cpu",60000]]' "the idle settle is measured, its length unchanged"

expect_eq "$(jq -c .frames_missing "$tmp/frames-results/testlane/phone/lane.json")" "[]" "no frame missing"
SAME_SCHEME=1 lane same
grep -q 'the scheme was not set' "$tmp/same.log" || fail "a scheme that did not change is not reported"

# A failed gate: a snapshot keeps the run and writes the gate on its lines, an official campaign rejects it, and a
# sampler that fails on its own (not exit 3) is no gate to keep a run over.
RED_GATE=3 lane red
grep -q -- '^record .*--kpi idle-mem .*--gate-failed=gate load failed: a busy host' "$tmp/sampled" \
  || fail "a snapshot did not keep the run with its gate: $(grep -- '--kpi idle-mem' "$tmp/sampled")"
grep -q -- '--rejected' "$tmp/sampled" && fail "a snapshot rejected a run over a gate"
TAG=campaign-1 RED_GATE=3 lane official
grep -q -- '^record .*--kpi idle-mem .*--rejected --reason gate: gate load failed: a busy host' "$tmp/sampled" \
  || fail "an official campaign did not reject the run: $(grep -- '--kpi idle-mem' "$tmp/sampled")"
grep -q -- '--gate-failed\|--samples' "$tmp/sampled" && fail "an official campaign kept a run over a gate"
RED_GATE=2 lane broken
grep -q -- '--gate-failed\|--samples' "$tmp/sampled" && fail "a snapshot kept a run although the sampler itself failed"

# A pass to the end that hits its limit is not run, and is not tried again.
SHORT_PASS=1 lane short
grep -q -- '--kpi mem-10k .*--status not run --reason .*the end was not reached within 1500 s' "$tmp/sampled" || fail "a short pass is not marked: $(grep -- mem-10k "$tmp/sampled")"
expect_eq "$(grep -c '^s05$' "$tmp/played")" 2 "a short pass: one round and one ballast control, no retry"

# A hello twin has the cells of the steps it plays and no others, and no frames.
printf 'id = "fix-ios-hello"\nhello_of = "fix-ios"\nplatform = "ios"\nbundle_id = "com.example.demo"\n' >"$tree/arms/fix/arm-ios-hello.toml"
tgit add -A
tgit commit --quiet -m twin
installed 0.1.2 "$(tgit rev-parse --short HEAD)"
sed -i.bak 's/"fix-ios"/"fix-ios-hello"/' "$tmp/state/basalt-lab/deploy-ios.jsonl"
lane twin fix-ios-hello
expect_eq "$(sed -n 's/^record .*--kpi \([^ ]*\) .*/\1/p' "$tmp/sampled" | sort -u | tr '\n' ' ')" "cold-start idle-cpu idle-mem warm-start " "a twin's KPI list"
grep -q '^control ' "$tmp/sampled" && fail "a twin ran a control"
expect_eq "$(sort -u "$tmp/played" | tr '\n' ' ')" "s01 s02 s03 " "a twin plays only what gives it a cell"

# An install that is not the campaign's is pending with the reason before anything is played.
rm "$tree/arms/fix/arm-ios-hello.toml"
tgit add -A
tgit commit --quiet -m no-twin
old="$(tgit rev-parse --short HEAD)"
installed 0.1.1 "$old"
lane version
grep -q -- '--kpi cold-start .*--status pending --reason the phone holds 0.1.1, the campaign is at 0.1.3' "$tmp/sampled" || fail "a stale version is not pending: $(head -n 3 "$tmp/sampled")"
expect_eq "$(wc -l <"$tmp/played" | tr -d ' ')" 0 "a stale arm is not played"
installed 0.1.3 "$old"
echo two >"$tree/core/a"
tgit commit --quiet -am two
installed 0.1.4 "$old"
lane sha
grep -q -- "--kpi cold-start .*--status pending --reason the installed LabSha $old differs" "$tmp/sampled" || fail "a stale LabSha is not pending: $(head -n 3 "$tmp/sampled")"
: >"$tmp/state/basalt-lab/deploy-ios.jsonl"
lane norecord
grep -q -- '--status pending --reason no LabSha recorded for the installed 0.1.4' "$tmp/sampled" || fail "an unrecorded install is not pending"
expect_eq "$(wc -l <"$tmp/played" | tr -d ' ')" 0 "an unrecorded arm is not played"
unset LAB_IOS_APPS_JSON XDG_STATE_HOME

# A recording's scratch goes to a folder of the run's own in the user's temp folder, the trace is dropped once its table is
# exported (kept with --keep-trace), and a killed run drops both. Stand-ins for xcrun, xcodebuild and xctrace record what
# the run hands them; TMPDIR is a directory of the test's own.
bin="$tmp/bin"; usertmp="$tmp/usertmp"; export FIXTURES="$tmp/fixtures" HANG_STARTED="$tmp/hang-started"
mkdir -p "$bin" "$usertmp" "$FIXTURES" "$tmp/dd/Build/Products"
export XCTRACE_TMP_ROOT="$usertmp" XCTRACE_CACHE_ROOT="$tmp/usercache"
: >"$tmp/dd/Build/Products/LabRunner.xctestrun"
cp "$tmp/info.xml" "$tmp/hitches-proc.xml" "$FIXTURES/"
echo '{"marks":{},"ops":[{"t0_ms":100500,"t1_ms":104000}]}' >"$FIXTURES/ops.json"
echo '{"result":{"apps":[{"url":"file:///Applications/Demo.app/"}]}}' >"$FIXTURES/apps.json"
echo '{"result":{"runningProcesses":[{"processIdentifier":35,"executable":"file:///Applications/Demo.app/Demo"}]}}' >"$FIXTURES/processes.json"
echo '{"id":"t","launch":{"reset":false},"ops":[{"op":"wait","ms":500},{"op":"swipe","dir":"up"}]}' >"$tmp/scenario.json"
cat >"$bin/xcrun" <<'SH'
#!/usr/bin/env bash
# Stand-in for xcrun: devicectl answers the app and its process, xctrace records its arguments and suffix and leaves the
# scratch file where a real recorder does (the user's temp folder moved by DIRHELPER_USER_DIR_SUFFIX), xcresulttool exports the ops attachment.
arg_after() { # <flag> <args...>: the word after the flag
  local want=$1 prev=""; shift
  for a in "$@"; do [[ "$prev" == "$want" ]] && { echo "$a"; return; }; prev=$a; done
}
case "$1" in
  devicectl)
    case " $* " in
      *" apps "*) cp "$FIXTURES/apps.json" "$(arg_after --json-output "$@")" ;;
      *" processes "*) cp "$FIXTURES/processes.json" "$(arg_after --json-output "$@")" ;;
      *" copy "*)
        src="$(arg_after --source "$@")"; dst="$(arg_after --destination "$@")"
        echo "$src $dst" >>"$COPIED"
        [[ "$src" == Documents/lab-footprint.jsonl ]] && cp "$FIXTURES/footprint.jsonl" "$dst" ;;
    esac ;;
  xctrace)
    out="$(arg_after --output "$@")"
    mkdir -p "$out"
    printf '%s\n' "$*" "SUFFIX=${DIRHELPER_USER_DIR_SUFFIX:-none}" >>"$RECORDED"
    printf 'scratch\n' >"$XCTRACE_TMP_ROOT/${DIRHELPER_USER_DIR_SUFFIX:-}/instruments-stub.ktrace" ;;
  xcresulttool)
    [[ " $* " != *" metrics "* ]] || { echo '[]'; exit 0; }
    att="$(arg_after --output-path "$@")"
    mkdir -p "$att"
    cp "$FIXTURES/ops.json" "$att/ops.json"
    echo '[{"attachments":[{"exportedFileName":"ops.json","suggestedHumanReadableName":"ops.json"}]}]' >"$att/manifest.json" ;;
esac
exit 0
SH
cat >"$bin/xcodebuild" <<'SH'
#!/usr/bin/env bash
# Stand-in for the test run; STUB_HANG holds it open, as a run in progress is, and marks that it has started.
if [[ -n "${STUB_HANG:-}" ]]; then echo $$ >"$HANG_STARTED"; sleep 5; fi
# STUB_STUCK never exits and ignores TERM, as after a lost phone.
if [[ -n "${STUB_STUCK:-}" ]]; then trap '' TERM; echo $$ >"$HANG_STARTED"; while :; do sleep 1; done; fi
exit 0
SH
cat >"$bin/xctrace" <<'SH'
#!/usr/bin/env bash
# Stand-in for xctrace export, which hitches.py calls: the trace's time-info and hitches tables.
case " $* " in
  *time-info*) cat "$FIXTURES/info.xml" ;;
  *hitches*) cat "$FIXTURES/hitches-proc.xml" ;;
esac
SH
chmod +x "$bin/xcrun" "$bin/xcodebuild" "$bin/xctrace"

RECORDED="$tmp/run1.recorded" env "PATH=$bin:$PATH" "TMPDIR=$usertmp" "IOS_RUNNER_DD=$tmp/dd" "LAB_DEVICES_JSON=$tmp/ok.json" \
  bash "$here/run.sh" play --bundle com.example.demo --scenario "$tmp/scenario.json" --hitches --no-container --out "$tmp/run1" >"$tmp/run1.log" 2>&1 \
  || { cat "$tmp/run1.log" >&2; fail "a harness run failed"; }
grep -q -- '^SUFFIX=basalt-lab-xctrace-' "$tmp/run1.recorded" || fail "the recording had no folder of its own: $(cat "$tmp/run1.recorded")"
grep -q -- "--time-limit 70s" "$tmp/run1.recorded" || fail "the recording has no time limit sized to its scenario: $(cat "$tmp/run1.recorded")"
[[ -f "$tmp/run1/hitches.json" ]] || fail "a harness run left no hitches.json"
[[ ! -e "$tmp/run1/hitches.trace" ]] || fail "a finished run keeps its trace"
expect_eq "$(ls -A "$usertmp")$(ls -A "$tmp/usercache")" "" "a finished run removes its folder"

# A scenario with a cpu op leaves the result bundle's metrics beside ops.json; one without does not.
echo '{"marks":{},"ops":[{"op":"cpu","t0_ms":100500,"t1_ms":104000}]}' >"$tmp/ops-cpu.json"
cp "$FIXTURES/ops.json" "$tmp/ops-plain.json"; cp "$tmp/ops-cpu.json" "$FIXTURES/ops.json"
COPIED="$tmp/copied" env "PATH=$bin:$PATH" "TMPDIR=$usertmp" "IOS_RUNNER_DD=$tmp/dd" "LAB_DEVICES_JSON=$tmp/ok.json" \
  bash "$here/run.sh" play --bundle com.example.demo --scenario "$tmp/scenario.json" --no-container --out "$tmp/run7" >"$tmp/run7.log" 2>&1 \
  || { cat "$tmp/run7.log" >&2; fail "a cpu play failed"; }
expect_eq "$(cat "$tmp/run7/metrics.json")" "[]" "the metrics of a cpu scenario"
[[ ! -e "$tmp/run4/metrics.json" ]] || fail "a scenario without a cpu op read the metrics"
cp "$tmp/ops-plain.json" "$FIXTURES/ops.json"

# The runner's own words for a pass that ran out of time are exit 5.
cat >"$tmp/short-xcodebuild" <<'SH'
#!/usr/bin/env bash
echo "error: -[LabScenarioTests testScenario] : failed - wheel: the end was not reached within 1500 s"
exit 65
SH
mkdir -p "$tmp/bin-short" && cp "$bin/xcrun" "$tmp/bin-short/" && mv "$tmp/short-xcodebuild" "$tmp/bin-short/xcodebuild" && chmod +x "$tmp/bin-short/"*
rc=0
env "PATH=$tmp/bin-short:$PATH" "TMPDIR=$usertmp" "IOS_RUNNER_DD=$tmp/dd" "LAB_DEVICES_JSON=$tmp/ok.json" \
  bash "$here/run.sh" play --bundle com.example.demo --scenario "$tmp/scenario.json" --no-container --out "$tmp/run6" >"$tmp/run6.log" 2>&1 || rc=$?
expect_eq "$rc" 5 "a failed limit"
grep -q 'run.sh: wheel: the end was not reached within 1500 s' "$tmp/run6.log" || fail "the limit is not named: $(cat "$tmp/run6.log")"

# A play from the container copies the footprint beside the Documents/lab copy, source and destination both named.
printf '{"t":1,"mib":100}\n' >"$FIXTURES/footprint.jsonl"
: >"$tmp/copied"
COPIED="$tmp/copied" env "PATH=$bin:$PATH" "TMPDIR=$usertmp" "IOS_RUNNER_DD=$tmp/dd" "LAB_DEVICES_JSON=$tmp/ok.json" \
  bash "$here/run.sh" play --bundle com.example.demo --scenario "$tmp/scenario.json" --out "$tmp/run4" >"$tmp/run4.log" 2>&1 \
  || { cat "$tmp/run4.log" >&2; fail "a container play failed"; }
grep -qxF "Documents/lab-footprint.jsonl $tmp/run4/lab-footprint.jsonl" "$tmp/copied" || fail "the footprint copy was not asked for: $(cat "$tmp/copied")"
[[ -f "$tmp/run4/lab-footprint.jsonl" ]] || fail "the footprint did not reach the run directory"

RECORDED="$tmp/run3.recorded" env "PATH=$bin:$PATH" "TMPDIR=$usertmp" "IOS_RUNNER_DD=$tmp/dd" "LAB_DEVICES_JSON=$tmp/ok.json" \
  bash "$here/run.sh" play --bundle com.example.demo --scenario "$tmp/scenario.json" --hitches --keep-trace --no-container --out "$tmp/run3" >"$tmp/run3.log" 2>&1 \
  || { cat "$tmp/run3.log" >&2; fail "a kept run failed"; }
[[ -d "$tmp/run3/hitches.trace" ]] || fail "--keep-trace did not keep the trace"
expect_eq "$(grep -c "kept trace: $tmp/run3/hitches.trace" "$tmp/run3.log")" "1" "--keep-trace prints the path once"
expect_eq "$(ls -A "$usertmp")$(ls -A "$tmp/usercache")" "" "a kept run removes its scratch folder"

# A test run that never exits is killed at the bound (the scenario's 2 s plus the margin) and fails the play.
rm -f "$HANG_STARTED"
rc=0
STUB_STUCK=1 LAB_RUN_MARGIN=1 env "PATH=$bin:$PATH" "TMPDIR=$usertmp" "IOS_RUNNER_DD=$tmp/dd" "LAB_DEVICES_JSON=$tmp/ok.json" \
  perl -e 'alarm 60; exec @ARGV' bash "$here/run.sh" play --bundle com.example.demo --scenario "$tmp/scenario.json" --no-container --out "$tmp/run5" >"$tmp/run5.log" 2>&1 || rc=$?
expect_eq "$rc" 1 "a stuck test run fails the play"
grep -q 'still running after 3 s, killed' "$tmp/run5.log" || fail "the stuck run is not reported: $(cat "$tmp/run5.log")"
kill -0 "$(cat "$HANG_STARTED")" 2>/dev/null && fail "the stuck test run is still alive"

# A killed run: TERM once the test run has started; the recording already wrote its scratch.
rm -f "$HANG_STARTED"
STUB_HANG=1 RECORDED="$tmp/run2.recorded" env "PATH=$bin:$PATH" "TMPDIR=$usertmp" "IOS_RUNNER_DD=$tmp/dd" "LAB_DEVICES_JSON=$tmp/ok.json" \
  bash "$here/run.sh" play --bundle com.example.demo --scenario "$tmp/scenario.json" --hitches --no-container --out "$tmp/run2" >"$tmp/run2.log" 2>&1 &
pid=$!
for _ in $(seq 1 100); do [[ -e "$HANG_STARTED" ]] && break; sleep 0.1; done
[[ -e "$HANG_STARTED" ]] || fail "the killed run never reached its test run"
kill -TERM "$pid"
wait "$pid" || true
kill -0 "$(cat "$HANG_STARTED")" 2>/dev/null && fail "a killed run leaves its test run alive"
expect_eq "$(ls -A "$usertmp")$(ls -A "$tmp/usercache")" "" "a killed run removes its folder"
[[ ! -e "$tmp/run2/hitches.trace" ]] || fail "a killed run keeps its trace"
echo "runner.test: ok"
