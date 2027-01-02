#!/usr/bin/env bash
# headless.sh prepare | tree|a11y|input: the NitroUI arm's testability commands (spec/arm-toml.md), XCUITest against the
# app on the pinned simulator, headless. prepare builds the app and the test bundle; a verb installs the app, runs the
# test and prints what it wrote (LAB_SHOTS=<dir>: input leaves a PNG per step there). The screenshot is scripts/sim-shot.sh.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$here/../../.." && pwd)"
verb="${1:-}" sim="${SWIFT_SIM:-iPhone 17}"
dd="$here/../build/headless"
destination="platform=iOS Simulator,name=$sim,arch=arm64"
case "$verb" in
  prepare)
    "$root/scripts/apple-slot" --build "$root/arms/nitro/build.sh" sim
    (cd "$here" && xcodegen generate --spec project.yml --quiet)
    exec "$root/scripts/apple-slot" --build xcodebuild -quiet -project "$here/NitroHeadless.xcodeproj" \
      -scheme NitroHeadless -destination "$destination" -derivedDataPath "$dd" build-for-testing
    ;;
  tree | a11y | input) ;;
  *) echo "usage: headless.sh prepare|tree|a11y|input" >&2; exit 2 ;;
esac
# What prepare built, without loading the project again: a verb has 60 s.
xctestrun="$(ls -t "$dd"/Build/Products/NitroHeadless_*.xctestrun | head -n 1)"
app="$here/../build/dd/Build/Products/Release-iphonesimulator/BasaltLab.app"
tmp="$(mktemp -d "${TMPDIR:-/tmp}/lab-headless.XXXXXX")"
trap 'rm -rf "$tmp"' EXIT
# An unsigned simulator build has no App Group: the photos come from the host's dataset.
export TEST_RUNNER_LAB_VERB="$verb" TEST_RUNNER_LAB_OUT="$tmp/out"
export TEST_RUNNER_LAB_DATASET_DIR="${LAB_DATASET_DIR:-${BASALT_LAB_HOME:-$HOME/BasaltLab}/dataset/images}"
[[ -z "${LAB_SHOTS:-}" ]] || export TEST_RUNNER_LAB_SHOTS="$LAB_SHOTS"
# shellcheck disable=SC2016
"$root/scripts/apple-slot" --sim sh -c 'xcrun simctl bootstatus "$0" -b >/dev/null && xcrun simctl install "$0" "$1" && shift && exec "$@"' \
  "$sim" "$app" xcodebuild -xctestrun "$xctestrun" -destination "$destination" -parallel-testing-enabled NO \
  -collect-test-diagnostics never test-without-building >"$tmp/log" 2>&1 && status=0 || status=$?
# Not -quiet: only this log names the check that failed, and times each XCUITest action.
[[ -z "${LAB_LOG:-}" ]] || cp "$tmp/log" "$LAB_LOG/$verb.log"
(( status == 0 )) || { cat "$tmp/log" >&2; exit 1; }
[[ -s "$tmp/out" ]] || { cat "$tmp/log" >&2; echo "headless.sh: the test wrote nothing" >&2; exit 1; }
cat "$tmp/out"
