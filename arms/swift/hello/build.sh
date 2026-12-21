#!/usr/bin/env bash
# build.sh <core|mac|ios|ios-run|all>: the hello app's whole Rust-to-Swift path. Run it inside the Apple slot (make hello-*).
#   core     cargo static libs for macOS, iOS and the iOS simulator -> library-mode Swift bindings -> an XCFramework
#   mac      core, then the SwiftPM Mac app wrapped as a bundle; runs it and expects the core's string
#   ios      core, then the xcodegen iPhone app, development-signed headless for the paired iPhone
#   ios-run  install the built app, launch it with --console and expect the core's string, screenshot the phone
#   all      core, mac, ios
# Output goes to HELLO_OUT (default build/hello at the repo root, untracked); the generated bindings and XCFramework to
# arms/swift/hello/Generated (untracked).
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$here/../../.." && pwd)"
# shellcheck source=../../../scripts/lab-env.sh
source "$root/scripts/lab-env.sh"
# shellcheck source=../../../scripts/lab-device.sh
source "$root/scripts/lab-device.sh"

out="${HELLO_OUT:-$root/build/hello}"
gen="$here/Generated"
crate="$root/spikes/hello-core"
ios_bundle_id=com.jkrumm.basaltlab.swift.hello.ios
export CARGO_TARGET_DIR="${CARGO_TARGET_DIR:-$out/target}"
export MACOSX_DEPLOYMENT_TARGET=14.0 IPHONEOS_DEPLOYMENT_TARGET=17.0
export CARGO_INCREMENTAL=0
# sccache only when installed; never in .cargo/config.toml (docs/spikes/toolchain.md).
if [[ -z "${RUSTC_WRAPPER:-}" && "${LAB_SCCACHE:-1}" == 1 ]] && command -v sccache >/dev/null 2>&1; then export RUSTC_WRAPPER=sccache; fi
if [[ -z "${CARGO_BUILD_JOBS:-}" ]]; then
  if command -v cargo-target-seed >/dev/null 2>&1; then CARGO_BUILD_JOBS="$(cargo-target-seed jobs)"; else CARGO_BUILD_JOBS=4; fi
  export CARGO_BUILD_JOBS
fi

targets=(aarch64-apple-darwin aarch64-apple-ios aarch64-apple-ios-sim)

core() {
  for t in "${targets[@]}"; do
    cargo build --locked --release --manifest-path "$crate/Cargo.toml" --target "$t"
  done
  rm -rf "$gen"
  mkdir -p "$gen/swift" "$gen/headers"
  local lib="$CARGO_TARGET_DIR/aarch64-apple-darwin/release/libhello_core.a"
  # library mode asks cargo for the crate's metadata, so it runs from inside the crate
  (cd "$crate" && uniffi-bindgen generate --library "$lib" --language swift --out-dir "$gen/raw" >/dev/null)
  cp "$gen/raw/hello_core.swift" "$gen/swift/"
  cp "$gen/raw/hello_coreFFI.h" "$gen/headers/"
  cp "$gen/raw/hello_coreFFI.modulemap" "$gen/headers/module.modulemap"
  rm -rf "$gen/raw"
  local args=()
  for t in "${targets[@]}"; do args+=(-library "$CARGO_TARGET_DIR/$t/release/libhello_core.a" -headers "$gen/headers"); done
  xcodebuild -create-xcframework "${args[@]}" -output "$gen/HelloCoreFFI.xcframework" >/dev/null
  echo "core: $gen/HelloCoreFFI.xcframework"
}

mac() {
  core
  (cd "$here" && swift build -c release --product HelloMac --scratch-path "$out/spm")
  local app="$out/mac/Basalt Lab Hello Swift.app" bin
  bin="$(cd "$here" && swift build -c release --product HelloMac --scratch-path "$out/spm" --show-bin-path)/HelloMac"
  rm -rf "$app"
  mkdir -p "$app/Contents/MacOS"
  cp "$bin" "$app/Contents/MacOS/HelloMac"
  cp "$here/Info-mac.plist.in" "$app/Contents/Info.plist"
  codesign --force --sign - "$app"
  local line
  line="$("$app/Contents/MacOS/HelloMac")"
  echo "mac: $line"
  [[ "$line" == *"hello from core"* ]] || { echo "mac: the app did not print the core's string" >&2; exit 1; }
}

ios() {
  core
  (cd "$here" && xcodegen generate --spec project.yml --quiet)
  trap 'rm -f "${KEY_FILE:-}"' EXIT
  paid_signing_setup
  # A generic destination: the build needs no unlocked phone (the device is already registered with the team).
  # LAB_VERSION and LAB_SHA come from scripts/ios-deploy.sh (arms.sh version, short HEAD sha); a hand build keeps the defaults.
  xcodebuild -quiet -project "$here/HelloIOS.xcodeproj" -scheme HelloIOS -configuration Debug -derivedDataPath "$out/dd" \
    -destination "generic/platform=iOS" "${SIGNING_ARGS[@]}" DEVELOPMENT_TEAM="$TEAM_ID" \
    MARKETING_VERSION="${LAB_VERSION:-0.0.1}" LAB_SHA="${LAB_SHA:-dev}" build
  echo "ios: $out/dd/Build/Products/Debug-iphoneos/HelloIOS.app"
}

ios_run() {
  local app="$out/dd/Build/Products/Debug-iphoneos/HelloIOS.app" dev log shot
  [[ -d "$app" ]] || { echo "ios-run: $app missing, run build.sh ios first" >&2; exit 1; }
  dev="$(device_id)"
  log="$out/ios-console.log"
  shot="${HELLO_SHOT:-$root/docs/spikes/toolchain-iphone.png}"
  xcrun devicectl device install app --device "$dev" "$app"
  xcrun devicectl device process launch --console --terminate-existing --device "$dev" "$ios_bundle_id" --lab-exit-after 20 >"$log" 2>&1 &
  local pid=$!
  sleep 8
  xcrun devicectl device capture screenshot --device "$dev" --destination "$shot" >/dev/null || echo "ios-run: screenshot failed" >&2
  # The status bar shows the owner's other apps and calls, and the repo is public: keep the middle (170 px off top and bottom).
  if [[ -f "$shot" ]]; then
    local w h
    w="$(sips -g pixelWidth "$shot" | awk '/pixelWidth/ {print $2}')"
    h="$(sips -g pixelHeight "$shot" | awk '/pixelHeight/ {print $2}')"
    sips -c "$((h - 340))" "$w" "$shot" >/dev/null
  fi
  wait "$pid" || true
  grep -m1 "hello from core" "$log" || { echo "ios-run: no 'hello from core' line in $log" >&2; tail -20 "$log" >&2; exit 1; }
}

case "${1:-}" in
  core) core ;;
  mac) mac ;;
  ios) ios ;;
  ios-run) ios_run ;;
  all) core; mac; ios ;;
  *) echo "usage: build.sh <core|mac|ios|ios-run|all>" >&2; exit 2 ;;
esac
