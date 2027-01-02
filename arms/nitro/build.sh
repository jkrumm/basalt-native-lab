#!/usr/bin/env bash
# build.sh <prepare|sim|device|kpi Release|Debug>: the NitroUI app. sim compiles only (apple-slot --build); device signs
# (apple-slot).
#   prepare  the core's XCFramework, the locked node_modules, the files the module bundles and the native projects' settings
#   sim      prepare, a Release build for the simulator
#   device   prepare, a development-signed Release build for the iPhone, stamped with LAB_VERSION and LAB_SHA
#   kpi      the two builds of scripts/kpi-build.sh: an unsigned device build; prepare only when it has not run
# LAB_CAS=<dir>: Xcode's compilation cache there (arm-nitro.yml carries it from run to run; unset, there is none).
# LAB_HELLO=1: the floor twin (arm-ios-hello.toml), the same project with empty screens, in a derived-data folder of its own.
# The settings `nitro-ui prepare` writes are shared, so the two never build at the same time.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$here/../.." && pwd)"
# shellcheck source=../../scripts/lab-env.sh
source "$root/scripts/lab-env.sh"
# shellcheck source=../../scripts/lab-device.sh
source "$root/scripts/lab-device.sh"

app="$here/app"
dd="$here/build/dd"
bundle=com.jkrumm.basaltlab.nitro.ios
env_file=()
signing_override=()
if [[ "${LAB_HELLO:-}" == 1 ]]; then
  dd="$here/build/dd-hello"
  bundle="$bundle.hello"
  env_file=(--env-file env/hello.env)
  # The twin opens no core, and its App ID has no App Group: app.json's group stays out of its signature.
  signing_override=(CODE_SIGN_ENTITLEMENTS=)
fi

settings() { (cd "$app" && ./node_modules/.bin/nitro-ui prepare ${env_file[@]+"${env_file[@]}"}); }

prepare() {
  FFI_KEEP=1 make -C "$root" --no-print-directory ffi-xcframework
  local resources="$app/Modules/LabNative/resources"
  rm -rf "$resources"
  mkdir -p "$resources"
  cp "$root/dataset/manifest.json" "$resources/manifest.json"
  cp -R "$root/dataset/reader" "$resources/reader"
  (cd "$app" && bun install --frozen-lockfile)
  settings
}

configuration=Release
xcb() { # <destination> <build settings...>
  local destination="$1"
  shift
  xcodebuild -quiet -project "$app/ios/NitroUI.xcodeproj" -scheme NitroUI -configuration "$configuration" \
    -derivedDataPath "$dd" -destination "$destination" PRODUCT_BUNDLE_IDENTIFIER="$bundle" \
    MARKETING_VERSION="${LAB_VERSION:-0.0.1}" LAB_SHA="${LAB_SHA:-dev}" ${signing_override[@]+"${signing_override[@]}"} \
    ${LAB_CAS:+COMPILATION_CACHE_ENABLE_CACHING=YES "COMPILATION_CACHE_CAS_PATH=$LAB_CAS"} "$@" build
}

case "${1:-}" in
  prepare) prepare ;;
  sim)
    prepare
    xcb "generic/platform=iOS Simulator" ARCHS=arm64 CODE_SIGNING_ALLOWED=NO
    ;;
  device)
    prepare
    trap 'rm -f "${KEY_FILE:-}"' EXIT
    paid_signing_setup
    # A generic destination: the build needs no unlocked phone.
    xcb "generic/platform=iOS" "${SIGNING_ARGS[@]}" DEVELOPMENT_TEAM="$TEAM_ID"
    ;;
  kpi)
    configuration="${2:?usage: build.sh kpi Release|Debug}"
    if [[ -f "$app/Modules/LabNative/resources/manifest.json" && -d "$app/node_modules" ]]; then settings; else prepare; fi
    xcb "generic/platform=iOS" CODE_SIGNING_ALLOWED=NO
    ;;
  *)
    echo "usage: build.sh <prepare|sim|device|kpi Release|Debug>" >&2
    exit 2
    ;;
esac
