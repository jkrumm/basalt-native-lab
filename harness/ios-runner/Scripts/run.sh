#!/usr/bin/env bash
# The iPhone runner's host side (docs/PROTOCOL.md section 4). Run it inside the Apple slot (make ios-selftest, make measure).
#   run.sh generate                        the Xcode project from project.yml (never committed)
#   run.sh build                           generate, then build-for-testing signed for the phone into build/ios-runner/dd
#   run.sh play --bundle ID --scenario F --out DIR [--control K] [--hitches [--system-app] [--keep-trace]] [--no-container]
#                                          play one scenario file against the app with that bundle id; DIR gets ops.json,
#                                          metrics.json (XCTest's metrics, when the scenario has a cpu op),
#                                          frames/*.png, lab/ (the app's Documents/lab), lab-footprint.jsonl (the app's
#                                          Documents/lab-footprint.jsonl), and with --hitches
#                                          hitches.xml (the Animation Hitches table) and hitches.json; the recording itself
#                                          (hitches.trace) only with --keep-trace, its path printed
#   run.sh a11y --bundle ID --out DIR [--arm arm-ios.toml]
#                                          the automatic items of spec/a11y.md; DIR/a11y.json. Without --arm the app is walked as it opens
#   run.sh selftest [--out DIR] [--keep-trace]
#                                          10 swipes against the system Settings app, then the hitch table (exit 0 or 1)
# Exit: 0 ok, 1 the run failed, 2 usage, 4 no reachable phone (the caller marks cells pending), 5 a pass to the end hit
# its time limit (the caller does not retry it).
# A test run still going LAB_RUN_MARGIN seconds (300) past its scenario's length (with --hitches plus LAB_ATTACH_WAIT;
# a11y: past 300 s) is killed and counts as failed.
# Environment handed to the bundle is TEST_RUNNER_LAB_*: xcodebuild forwards it without the prefix (the bundle runs on the
# phone and reads no host path, so the scenario travels as JSON).
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$here/../../.." && pwd)"
cd "$root"
# shellcheck source=../../../scripts/lab-env.sh
source scripts/lab-env.sh
# shellcheck source=../../../scripts/lab-device.sh
source scripts/lab-device.sh
# shellcheck source=../../../scripts/xctrace-scratch.sh
source scripts/xctrace-scratch.sh

proj="harness/ios-runner/LabRunner.xcodeproj"
dd="${IOS_RUNNER_DD:-$root/build/ios-runner/dd}"
settings_id=com.apple.Preferences
attach_wait=${LAB_ATTACH_WAIT:-8}
# What a run may take beyond its scenario's own length: the runner's install and launch, and gestures slower than counted.
run_margin=${LAB_RUN_MARGIN:-300}
run_pid=""
trace_pid=""
trace_out=""
keep_trace=0

die() { echo "run.sh: $*" >&2; exit "${2:-1}"; }

generate() { (cd harness/ios-runner && xcodegen generate --spec project.yml --quiet); }

build() {
  generate
  paid_signing_setup # TEAM_ID, SIGNING_ARGS, KEY_FILE
  xcodebuild -quiet -project "$proj" -scheme LabRunner -configuration Debug -derivedDataPath "$dd" \
    -destination "generic/platform=iOS" "${SIGNING_ARGS[@]}" DEVELOPMENT_TEAM="$TEAM_ID" CODE_SIGNING_ALLOWED=YES build-for-testing
}

# "<pid> <process name>" of the app with this bundle id on the phone, from its install path and the running processes
# (xctrace attaches to a device process by name; a pid is not found there).
app_process() { # <udid> <bundle id>
  local apps procs url
  apps="$(mktemp)"
  procs="$(mktemp)"
  xcrun devicectl device info apps --device "$1" --include-all-apps --bundle-id "$2" --json-output "$apps" >/dev/null 2>&1 || true
  url="$(jq -r '.result.apps[0].url // empty' "$apps" 2>/dev/null)"
  if [[ -n "$url" ]]; then
    xcrun devicectl device info processes --device "$1" --json-output "$procs" >/dev/null 2>&1 || true
    jq -r --arg u "$url" '[.result.runningProcesses[]? | select((.executable // "") | startswith($u)) | "\(.processIdentifier) \(.executable | split("/") | last)"][0] // empty' "$procs"
  fi
  rm -f "$apps" "$procs"
}

# Attach Animation Hitches as soon as the app runs (the test holds LAB_ATTACH_WAIT seconds after launch for this).
# An app of ours is development signed and attaches by name; a system app (the self-test's Settings) does not, so `system`
# records every process and hitches.py keeps the rows of the app's process.
record_hitches() { # <udid> <bundle id> <trace> <attach|system> <seconds>
  local proc=""
  for _ in $(seq 1 180); do
    proc="$(app_process "$1" "$2")"
    [[ -n "$proc" ]] && break
    sleep 1
  done
  [[ -n "$proc" ]] || { echo "run.sh: $2 never showed up on the phone to attach to" >&2; return 1; }
  rm -rf "$3"
  printf '%s\n' "${proc#* }" >"$3.process"
  if [[ "$4" == system ]]; then
    DIRHELPER_USER_DIR_SUFFIX="$XCT_NAME" TMPDIR="$XCT_TMP/" xcrun xctrace record --template 'Animation Hitches' --device "$1" --all-processes --output "$3" --time-limit "$5"s --no-prompt
  else
    DIRHELPER_USER_DIR_SUFFIX="$XCT_NAME" TMPDIR="$XCT_TMP/" xcrun xctrace record --template 'Animation Hitches' --device "$1" --attach "${proc#* }" --output "$3" --time-limit "$5"s --no-prompt
  fi
}

# Seconds a scenario plays for at most, with the defaults LabScenarioTests.swift reads (press 500 ms, repeat n 1, wait_ready
# 30 s); a screenshot or a gesture counts 1 s. Sizes the trace's time limit.
scenario_seconds() { # <scenario>
  jq -r 'def t: if .op == "wheel" then .seconds * 1000
      elif .op == "repeat" then (.n // 1) * ([.ops[] | t] | add // 0)
      elif .op == "wait_ready" then (.timeout_s // 30) * 1000
      elif .op == "type" and .interval_ms then (.text | length) * (.interval_ms + 500)
      elif .op == "wait" or .op == "cpu" then (.ms // 0)
      elif .op == "press" then (.ms // 500)
      elif .op == "drag" then (.ms // 1000)
      elif .op == "mark" then 0
      else 1000 end;
    ([.ops[] | t] | add // 0) / 1000 | ceil' "$1"
}

# TERM, then KILL for a process still there 10 s later.
stop_run() {
  [[ -n "$run_pid" ]] || return 0
  kill -TERM "$run_pid" 2>/dev/null || true
  for _ in $(seq 1 100); do
    kill -0 "$run_pid" 2>/dev/null || break
    sleep 0.1
  done
  kill -KILL "$run_pid" 2>/dev/null || true
  wait "$run_pid" 2>/dev/null || true
  run_pid=""
}

# Runs a command for at most that long, its output in the log: exit 124 when it had to be killed. A phone lost mid-run
# leaves xcodebuild logging the error and never exiting, with the Apple slot held.
bounded() { # <seconds> <log> <command...>
  local limit="$1" log="$2" end rc=0
  shift 2
  "$@" >"$log" 2>&1 &
  run_pid=$!
  end=$((SECONDS + limit))
  while kill -0 "$run_pid" 2>/dev/null; do
    if ((SECONDS >= end)); then
      stop_run
      echo "run.sh: still running after $limit s, killed" >>"$log"
      return 124
    fi
    sleep 1
  done
  wait "$run_pid" || rc=$?
  run_pid=""
  return "$rc"
}

# SIGINT is how xctrace stops and saves a recording; the wait lets it finish the save.
stop_trace() {
  if [[ -n "$trace_pid" ]]; then
    pkill -INT -P "$trace_pid" xctrace 2>/dev/null || true
    wait "$trace_pid" 2>/dev/null || true
    trace_pid=""
  fi
}

# A trace is scratch once its table is exported: a run keeps hitches.json, and the recording only when --keep-trace asks.
drop_trace() { # <run dir>
  xct_drop
  if (( keep_trace )) && [[ -e "$1/hitches.trace" ]]; then
    echo "run.sh: kept trace: $1/hitches.trace"
  else
    rm -rf "$1/hitches.trace"
  fi
}

play() {
  local bundle="" scenario="" out="" control="" hitches=0 container=1 attach=attach
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --bundle) bundle="$2"; shift 2 ;;
      --scenario) scenario="$2"; shift 2 ;;
      --out) out="$2"; shift 2 ;;
      --control) control="$2"; shift 2 ;;
      --hitches) hitches=1; shift ;;
      --system-app) attach=system; shift ;;
      --keep-trace) keep_trace=1; shift ;;
      --no-container) container=0; shift ;;
      *) die "play: unknown argument $1" 2 ;;
    esac
  done
  [[ -n "$bundle" && -f "$scenario" && -n "$out" ]] || die "play: --bundle, --scenario <file> and --out are required" 2
  local udid xctestrun json rc=0 status seconds limit
  status="$(scripts/ios-device.sh status || true)"
  [[ "$status" == reachable ]] || die "$status" 4
  udid="$(scripts/ios-device.sh udid)"
  xctestrun="$(ls "$dd"/Build/Products/*.xctestrun 2>/dev/null | head -n 1 || true)"
  [[ -n "$xctestrun" ]] || die "no built runner under $dd: run Scripts/run.sh build first" 2
  json="$(jq -c . "$scenario")"
  seconds="$(scenario_seconds "$scenario")"
  rm -rf "$out"
  mkdir -p "$out/frames"

  # A stale instance would be the one the recorder attaches to; the test relaunches the app anyway.
  local old
  old="$(app_process "$udid" "$bundle")"
  [[ -z "$old" ]] || xcrun devicectl device process terminate --device "$udid" --pid "${old%% *}" >/dev/null 2>&1 || true

  local wait=0
  if (( hitches )); then
    wait="$attach_wait"
    trace_out="$out"
    xct_new
    # The recording ends at its scenario's length, the attach wait and a minute for the launch: never a run's whole day.
    record_hitches "$udid" "$bundle" "$out/hitches.trace" "$attach" "$((attach_wait + seconds + 60))" >"$out/xctrace.log" 2>&1 &
    trace_pid=$!
  fi
  limit=$((wait + seconds + run_margin))
  TEST_RUNNER_LAB_BUNDLE_ID="$bundle" TEST_RUNNER_LAB_SCENARIO="$json" TEST_RUNNER_LAB_CONTROL="$control" \
    TEST_RUNNER_LAB_ATTACH_WAIT="$wait" \
    bounded "$limit" "$out/xcodebuild.log" xcodebuild test-without-building -xctestrun "$xctestrun" -destination "id=$udid" -resultBundlePath "$out/run.xcresult" \
    -collect-test-diagnostics never -only-testing:LabRunnerUITests/LabScenarioTests/testScenario || rc=$?
  stop_trace
  if (( rc != 0 )); then
    tail -n 30 "$out/xcodebuild.log" >&2
    local short
    if short="$(grep -m 1 -o 'wheel: the end was not reached within [0-9]* s' "$out/xcodebuild.log")"; then die "$short" 5; fi
    die "the scenario run failed (xcodebuild exit $rc, log $out/xcodebuild.log)"
  fi

  collect_attachments "$out"
  [[ -f "$out/ops.json" ]] || die "the run left no ops.json attachment (log $out/xcodebuild.log)"
  if jq -e 'any(.ops[]; .op == "cpu")' "$out/ops.json" >/dev/null; then
    # A metric that cannot be read costs the idle-cpu cell only, not the run's other figures.
    xcrun xcresulttool get test-results metrics --path "$out/run.xcresult" >"$out/metrics.json" \
      || echo "run.sh: xcresulttool could not read the metrics of $out/run.xcresult" >&2
  fi
  if (( container )); then
    xcrun devicectl device copy from --device "$udid" --domain-type appDataContainer --domain-identifier "$bundle" \
      --source Documents/lab --destination "$out/lab" >"$out/devicectl.log" 2>&1 \
      || echo "run.sh: no Documents/lab in the container of $bundle (log $out/devicectl.log)" >&2
    xcrun devicectl device copy from --device "$udid" --domain-type appDataContainer --domain-identifier "$bundle" \
      --source Documents/lab-footprint.jsonl --destination "$out/lab-footprint.jsonl" >>"$out/devicectl.log" 2>&1 \
      || echo "run.sh: no Documents/lab-footprint.jsonl in the container of $bundle (log $out/devicectl.log)" >&2
  fi
  if (( hitches )); then
    [[ -d "$out/hitches.trace" ]] || die "no hitches.trace was recorded (log $out/xctrace.log)"
    DIRHELPER_USER_DIR_SUFFIX="$XCT_NAME" TMPDIR="$XCT_TMP/" python3 -I "$here/hitches.py" --trace "$out/hitches.trace" --ops "$out/ops.json" --out "$out/hitches.json" --table-out "$out/hitches.xml" \
      --process "$(cat "$out/hitches.trace.process")"
    drop_trace "$out"
    trace_out=""
  fi
}

a11y() {
  local bundle="" out="" arm="" targets="" udid xctestrun rc=0 status att file
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --bundle) bundle="$2"; shift 2 ;;
      --out) out="$2"; shift 2 ;;
      --arm) arm="$2"; shift 2 ;;
      *) die "a11y: unknown argument $1" 2 ;;
    esac
  done
  [[ -n "$bundle" && -n "$out" && ( -z "$arm" || -f "$arm" ) ]] || die "a11y: --bundle and --out are required, --arm names a file" 2
  status="$(scripts/ios-device.sh status || true)"
  [[ "$status" == reachable ]] || die "$status" 4
  udid="$(scripts/ios-device.sh udid)"
  xctestrun="$(ls "$dd"/Build/Products/*.xctestrun 2>/dev/null | head -n 1 || true)"
  [[ -n "$xctestrun" ]] || die "no built runner under $dd: run Scripts/run.sh build first" 2
  if [[ -n "$arm" ]]; then
    targets="$(python3 -I "$here/translate.py" --targets "$arm")"
  fi
  rm -rf "$out"
  mkdir -p "$out"
  TEST_RUNNER_LAB_BUNDLE_ID="$bundle" TEST_RUNNER_LAB_A11Y_TARGETS="$targets" \
    bounded "$((300 + run_margin))" "$out/xcodebuild.log" xcodebuild test-without-building -xctestrun "$xctestrun" -destination "id=$udid" -destination-timeout 60 \
    -collect-test-diagnostics never -resultBundlePath "$out/run.xcresult" -only-testing:LabRunnerUITests/LabA11yTests/testA11y || rc=$?
  if (( rc != 0 )); then
    tail -n 30 "$out/xcodebuild.log" >&2
    die "the a11y walk failed (xcodebuild exit $rc, log $out/xcodebuild.log)"
  fi
  att="$out/attachments"
  xcrun xcresulttool export attachments --path "$out/run.xcresult" --output-path "$att" >/dev/null
  file="$(jq -r '[.[]?.attachments[]? | select(.suggestedHumanReadableName | startswith("a11y")) | .exportedFileName][0] // empty' "$att/manifest.json")"
  [[ -n "$file" ]] || die "the walk left no a11y.json attachment (log $out/xcodebuild.log)"
  cp "$att/$file" "$out/a11y.json"
  jq -r '.[] | "\(.item) \(.result)", (.details[:5][] | "    \(.)")' "$out/a11y.json"
}

# ops.json and the frames out of the result bundle's attachments.
collect_attachments() { # <out>
  local att="$1/attachments" file name
  xcrun xcresulttool export attachments --path "$1/run.xcresult" --output-path "$att" >/dev/null
  while IFS=$'\t' read -r file name; do
    case "$name" in
      ops*.json) cp "$att/$file" "$1/ops.json" ;;
      frame-*.png)
        name="${name#frame-}"
        cp "$att/$file" "$1/frames/${name%%.png*}.png"
        crop_status_bar "$1/frames/${name%%.png*}.png"
        ;;
    esac
  done < <(jq -r '.[]?.attachments[]? | [.exportedFileName, .suggestedHumanReadableName] | @tsv' "$att/manifest.json")
}

# The status bar shows the owner's other apps and calls and the repo is public: keep the middle (170 px off top and bottom).
crop_status_bar() { # <png>
  local w h
  w="$(sips -g pixelWidth "$1" | awk '/pixelWidth/ {print $2}')"
  h="$(sips -g pixelHeight "$1" | awk '/pixelHeight/ {print $2}')"
  sips -c "$((h - 340))" "$w" "$1" >/dev/null
}

selftest() {
  local out="$root/build/ios-runner/selftest" keep=()
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --out) out="$2"; shift 2 ;;
      --keep-trace) keep=(--keep-trace); shift ;;
      *) die "selftest: unknown argument $1" 2 ;;
    esac
  done
  build
  play --bundle "$settings_id" --scenario harness/ios-runner/selftest/settings-swipes.json --out "$out" --hitches --system-app --no-container ${keep[@]+"${keep[@]}"}
  local swipes
  swipes="$(jq -r '.swipes' "$out/ops.json")"
  [[ "$swipes" == 10 ]] || die "selftest: $swipes swipes played, want 10"
  grep -q 'hitches' "$out/hitches.xml" || die "selftest: no Animation Hitches table in $out/hitches.xml"
  echo "selftest: ok swipes=$swipes $(python3 -I -c 'import json,sys; d=json.load(open(sys.argv[1])); print("hitch_rows=%d events=%d ratio=%s" % (d["rows"], d["events"], d["ratio"]))' "$out/hitches.json") out=$out"
}

cleanup() {
  stop_run
  stop_trace
  [[ -z "$trace_out" ]] || drop_trace "$trace_out"
  rm -f "${KEY_FILE:-}"
}
trap cleanup EXIT
# A signal ends the run through the exit trap, so a killed run drops its trace too.
trap 'exit 130' INT
trap 'exit 143' TERM

verb="${1:-}"
[[ $# -gt 0 ]] && shift
case "$verb" in
  generate) generate ;;
  build) build ;;
  play) play "$@" ;;
  a11y) a11y "$@" ;;
  selftest) selftest "$@" ;;
  *) die "usage: run.sh generate|build|play|a11y|selftest" 2 ;;
esac
