#!/usr/bin/env bash
# headless.sh <mac|ios> prepare | tree|a11y|screenshot|input: the Swift arm's testability commands (spec/arm-toml.md). The
# test bundle of this directory runs inside the app's process (Mac: no window on a display; iPhone: the pinned simulator,
# headless). prepare builds it; a verb runs it and prints what it wrote (screenshot: to $LAB_SHOT). The iPhone arm's
# screenshot is scripts/sim-shot.sh.
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
platform="${1:-}" verb="${2:-}" sim="${SWIFT_SIM:-iPhone 17}"
swift="$root/arms/swift"
xcb=(xcodebuild -quiet -project "$swift/BasaltLab.xcodeproj" -derivedDataPath "$swift/build/dd" -configuration Debug
  -parallel-testing-enabled NO CODE_SIGNING_ALLOWED=NO)
case "$platform" in
  mac) destination="platform=macOS,arch=arm64" slot=() boot=()
    xcb+=(-scheme LabMacHeadless -destination "$destination") ;;
  ios)
    destination="platform=iOS Simulator,name=$sim,arch=arm64"
    xcb+=(-scheme LabPhoneHeadless -destination "$destination")
    slot=(--sim)
    boot=(sh -c 'xcrun simctl bootstatus "$0" -b >/dev/null && exec "$@"' "$sim")
    ;;
  *) echo "usage: headless.sh mac|ios prepare|tree|a11y|screenshot|input" >&2; exit 2 ;;
esac
case "$verb" in
  prepare)
    make -C "$root" --no-print-directory swift-generate
    exec "$root/scripts/apple-slot" --build "${xcb[@]}" build-for-testing
    ;;
  tree | a11y | input | screenshot)
    # What prepare built, without loading the project and its packages again: a verb has 60 s.
    scheme=LabMacHeadless
    [[ "$platform" == mac ]] || scheme=LabPhoneHeadless
    xctestrun="$(ls -t "$swift/build/dd/Build/Products/${scheme}"_*.xctestrun | head -n 1)"
    xcb=(xcodebuild -quiet -xctestrun "$xctestrun" -destination "$destination" -parallel-testing-enabled NO)
    ;;
  *) echo "usage: headless.sh mac|ios prepare|tree|a11y|screenshot|input" >&2; exit 2 ;;
esac
tmp="$(mktemp -d "${TMPDIR:-/tmp}/lab-headless.XXXXXX")"
trap 'rm -rf "$tmp"' EXIT
out="$tmp/out"
[[ "$verb" != screenshot ]] || out="${LAB_SHOT:?headless.sh: LAB_SHOT is not set}"
rm -f "$out"
TEST_RUNNER_LAB_VERB="$verb" TEST_RUNNER_LAB_OUT="$out" \
  "$root/scripts/apple-slot" ${slot[@]+"${slot[@]}"} ${boot[@]+"${boot[@]}"} "${xcb[@]}" test-without-building >"$tmp/log" 2>&1 ||
  { cat "$tmp/log" >&2; exit 1; }
[[ -s "$out" ]] || { cat "$tmp/log" >&2; echo "headless.sh: the test wrote nothing" >&2; exit 1; }
[[ "$verb" == screenshot ]] || cat "$out"
