#!/usr/bin/env bash
# sim-shot.sh prepare <arm> | shot <arm> <file.png>: the screenshot command of an iPhone arm whose stack renders no headless
# picture of its own (spec/arm-toml.md): the arm's simulator build on the pinned simulator, no GUI session. prepare builds it.
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
verb="${1:-}" arm="${2:-}" sim="${SWIFT_SIM:-iPhone 17}"
case "$arm" in
  swift-ios) target=swift-build-phone app="$root/arms/swift/build/dd/Build/Products/Release-iphonesimulator/Basalt Lab.app" ;;
  expo-ios) target=expo-build app="$root/arms/expo/build/dd/Build/Products/Release-iphonesimulator/BasaltLab.app" ;;
  nitro-ios) target=nitro-build app="$root/arms/nitro/build/dd/Build/Products/Release-iphonesimulator/BasaltLab.app" ;;
  nsh-ios) target=nsh-sim app="$root/arms/nsh/app/.nsh/out/sim/Basalt Lab nsh.app" ;;
  exact-ios) target=exact-sim app="$root/arms/exact/app/.exact/out/ios/simulator/BasaltLabexact.app" ;;
  *) echo "usage: sim-shot.sh prepare|shot swift-ios|expo-ios|nitro-ios|nsh-ios|exact-ios [file.png]" >&2; exit 2 ;;
esac
case "$verb" in
  prepare) exec make -C "$root" --no-print-directory "$target" ;;
  shot)
    out="${3:?sim-shot: the PNG to write}"
    bundle="$("$root/scripts/arms.sh" bundle "$arm")"
    # An unsigned simulator build has no App Group: the photos come from the host's dataset.
    export SIMCTL_CHILD_LAB_DATASET_DIR="${LAB_DATASET_DIR:-${BASALT_LAB_HOME:-$HOME/BasaltLab}/dataset/images}"
    exec "$root/scripts/apple-slot" --sim sh -c '
      set -e
      xcrun simctl bootstatus "$1" -b >/dev/null
      xcrun simctl install "$1" "$2"
      xcrun simctl launch --terminate-running-process "$1" "$3" --lab-goto board >/dev/null
      sleep 3
      xcrun simctl io "$1" screenshot "$4"' sh "$sim" "$app" "$bundle" "$out"
    ;;
  *) echo "usage: sim-shot.sh prepare|shot swift-ios|expo-ios|nitro-ios|nsh-ios|exact-ios [file.png]" >&2; exit 2 ;;
esac
