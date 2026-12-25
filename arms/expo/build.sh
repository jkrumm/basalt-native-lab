#!/usr/bin/env bash
# build.sh <prepare|sim|device|kpi Release|Debug>: the Expo app. sim compiles only (apple-slot --build); device signs (apple-slot).
#   prepare  the core's React Native package, the locked node_modules and the files the lab-port pod bundles
#   sim      prepare, expo prebuild, an unsigned Release build for the simulator
#   device   prepare, expo prebuild, a development-signed Release build for the iPhone, stamped with LAB_VERSION and LAB_SHA
#   kpi      the two builds of scripts/kpi-build.sh: an unsigned device build; prepare and prebuild only when ios/ is missing
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$here/../.." && pwd)"
# shellcheck source=../../scripts/lab-env.sh
source "$root/scripts/lab-env.sh"
# shellcheck source=../../scripts/lab-device.sh
source "$root/scripts/lab-device.sh"

app="$here/lab"
out="$here/build"
dd="$out/dd"
# LAB_HELLO=1: the floor twin (arm-ios-hello.toml), the same project with empty screens, in a derived-data folder of its own.
if [[ "${LAB_HELLO:-}" == 1 ]]; then
  export LAB_HELLO EXPO_PUBLIC_LAB_HELLO=1
  dd="$out/dd-hello"
fi
if [[ -z "${RUSTC_WRAPPER:-}" && "${LAB_SCCACHE:-1}" == 1 ]] && command -v sccache >/dev/null 2>&1; then export RUSTC_WRAPPER=sccache; fi

prepare() {
  # The app's copy of the package holds what was generated when it was installed, so it is built first and installed anew.
  "$root/scripts/apple-slot" --build "$root/core/ffi/build-rn.sh"
  "$root/scripts/apple-slot" --build "$app/modules/lab-port/ios/core-bindings.sh"
  rm -rf "$app/node_modules/react-native-lab-core"
  (cd "$app" && bun install --frozen-lockfile)
  local resources="$app/modules/lab-port/ios/resources"
  rm -rf "$resources"
  mkdir -p "$resources"
  cp "$root/dataset/manifest.json" "$resources/manifest.json"
  cp -R "$root/dataset/reader" "$resources/reader"
}

prebuild() { (cd "$app" && CI=1 ./node_modules/.bin/expo prebuild --platform ios --clean); }

configuration=Release
xcb() { # <destination> <signing args...>
  local destination="$1"
  shift
  xcodebuild -quiet -workspace "$app/ios/BasaltLab.xcworkspace" -scheme BasaltLab -configuration "$configuration" \
    -derivedDataPath "$dd" -destination "$destination" "$@" build
}

case "${1:-}" in
  prepare) prepare ;;
  sim)
    prepare
    prebuild
    xcb "generic/platform=iOS Simulator" ARCHS=arm64 CODE_SIGNING_ALLOWED=NO
    ;;
  device)
    prepare
    prebuild
    trap 'rm -f "${KEY_FILE:-}"' EXIT
    paid_signing_setup
    # A generic destination: the build needs no unlocked phone.
    xcb "generic/platform=iOS" "${SIGNING_ARGS[@]}" DEVELOPMENT_TEAM="$TEAM_ID"
    ;;
  kpi)
    configuration="${2:?usage: build.sh kpi Release|Debug}"
    if [[ ! -d "$app/ios/BasaltLab.xcworkspace" ]]; then
      prepare
      prebuild
    fi
    # A Debug build loads its script from Metro unless forced: the fixed edit is JavaScript and has to be built in.
    FORCE_BUNDLING=1 xcb "generic/platform=iOS" CODE_SIGNING_ALLOWED=NO
    ;;
  *)
    echo "usage: build.sh <prepare|sim|device|kpi Release|Debug>" >&2
    exit 2
    ;;
esac
