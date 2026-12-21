#!/usr/bin/env bash
# build.sh <core|prebuild|ios|ios-run|all>: the Expo hello app's whole Rust-to-iPhone path. Run it inside the Apple slot (make expo-*).
#   core      hello-core at uniffi 0.31 (the version ubrn pins) -> ubrn: static libs, XCFramework, TS and C++ bindings, turbo module
#   prebuild  expo prebuild --platform ios (the native project and pods)
#   ios       Release build (JS bundled in), development-signed headless for the paired iPhone
#   ios-run   install, launch with --console, expect the core's string and the four theme names, terminate the app
#   all       core, prebuild, ios
# Output goes to HELLO_OUT (default build/expo at the repo root, untracked). Every step prints "step=<name> seconds=<n>".
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$here/../../.." && pwd)"
# shellcheck source=../../../scripts/lab-env.sh
source "$root/scripts/lab-env.sh"
# shellcheck source=../../../scripts/lab-device.sh
source "$root/scripts/lab-device.sh"

out="${HELLO_OUT:-$root/build/expo}"
lib="$here/modules/hello-core"
bundle_id=com.jkrumm.basaltlab.expo.hello
themes=(light dark light-contrast dark-contrast)
export CARGO_INCREMENTAL=0
# sccache only when installed; never in .cargo/config.toml (docs/spikes/toolchain.md).
if [[ -z "${RUSTC_WRAPPER:-}" && "${LAB_SCCACHE:-1}" == 1 ]] && command -v sccache >/dev/null 2>&1; then export RUSTC_WRAPPER=sccache; fi

timed() { # timed <name> <fn>
  local t0=$SECONDS
  "${@:2}"
  echo "step=$1 seconds=$((SECONDS - t0))"
}

install_js() { (cd "$here" && bun install --frozen-lockfile); }

core_() {
  # ubrn 0.31.0-8 reads uniffi 0.31 metadata only (docs/spikes/expo.md): the spike crate is built from a copy at that version.
  rm -rf "$out/hello-core"
  mkdir -p "$out"
  cp -R "$root/spikes/hello-core" "$out/hello-core"
  rm -rf "$out/hello-core/target"
  # the lock of that copy is tracked, so the build is --locked like the Swift arm's (cargo update -p uniffi --precise 0.31.0)
  cp "$here/hello-core.uniffi031.lock" "$out/hello-core/Cargo.lock"
  sed -i '' 's/uniffi = "=0.32.0"/uniffi = "=0.31.0"/' "$out/hello-core/Cargo.toml"
  grep -q 'uniffi = "=0.31.0"' "$out/hello-core/Cargo.toml" || { echo "core: the uniffi pin in the copy did not change" >&2; exit 1; }
  rm -rf "$lib/cpp" "$lib/ios" "$lib/src/generated" "$lib/HelloCoreFramework.xcframework"
  (cd "$lib" && "$here/node_modules/.bin/ubrn" build ios --config ubrn.config.yaml --and-generate --release)
}

prebuild_() { (cd "$here" && CI=1 ./node_modules/.bin/expo prebuild --platform ios --clean); }

ios_() {
  trap 'rm -f "${KEY_FILE:-}"' EXIT
  paid_signing_setup
  # A generic destination: the build needs no unlocked phone (the device is already registered with the team).
  xcodebuild -quiet -workspace "$here/ios/BasaltLabHello.xcworkspace" -scheme BasaltLabHello -configuration Release \
    -derivedDataPath "$out/dd" -destination "generic/platform=iOS" "${SIGNING_ARGS[@]}" DEVELOPMENT_TEAM="$TEAM_ID" build
  echo "ios: $out/dd/Build/Products/Release-iphoneos/BasaltLabHello.app"
}

ios_run() {
  local app="$out/dd/Build/Products/Release-iphoneos/BasaltLabHello.app" dev log pid i
  [[ -d "$app" ]] || { echo "ios-run: $app missing, run build.sh ios first" >&2; exit 1; }
  dev="$(device_id)"
  log="$out/ios-console.log"
  mkdir -p "$out"
  xcrun devicectl device install app --device "$dev" "$app"
  xcrun devicectl device process launch --console --terminate-existing --device "$dev" "$bundle_id" >"$log" 2>&1 &
  pid=$!
  # The app logs the core's string and the four theme names, then keeps running; wait for the last name, then end the console.
  for i in $(seq 1 60); do
    grep -q "theme: dark-contrast" "$log" && break
    kill -0 "$pid" 2>/dev/null || break
    sleep 1
  done
  kill "$pid" 2>/dev/null || true
  wait "$pid" 2>/dev/null || true
  xcrun devicectl device process terminate --device "$dev" --pid "$(xcrun devicectl device info processes --device "$dev" --json-output /dev/stdout 2>/dev/null | jq -r '.result.runningProcesses[]? | select(.executable | endswith("/BasaltLabHello.app/BasaltLabHello")) | .processIdentifier' | head -n1)" >/dev/null 2>&1 || true
  grep -m1 "hello from core" "$log" || { echo "ios-run: no 'hello from core' line in $log" >&2; tail -20 "$log" >&2; exit 1; }
  # one "themes:" line names all four, then the active theme is logged on every switch
  tr -d '\r' <"$log" | grep -q "^themes: light, dark, light-contrast, dark-contrast$" || { echo "ios-run: no 'themes:' line with the four names in $log" >&2; exit 1; }
  echo "ios-run: four themes: ${themes[*]}"
}

case "${1:-}" in
  core) timed core core_ ;;
  prebuild) timed prebuild prebuild_ ;;
  ios) timed ios ios_ ;;
  ios-run) ios_run ;;
  all) install_js; timed core core_; timed prebuild prebuild_; timed ios ios_ ;;
  *) echo "usage: build.sh <core|prebuild|ios|ios-run|all>" >&2; exit 2 ;;
esac
