#!/usr/bin/env bash
# Rune hello on the paired iPhone: profile -> bundle -> install -> verify. Run it inside the Apple slot (make rune-hello-ios).
#   scripts/rune-ios.sh src       clone Rune at the pinned rev into arms/rune/.rune-src (its scripts/ios-app is the bundler)
#   scripts/rune-ios.sh install   build the device binary, sign it, devicectl install, print the apps count
# The device and the signing credentials resolve at run time through scripts/lab-device.sh; none is tracked.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
# shellcheck source=lab-env.sh
source scripts/lab-env.sh
# shellcheck source=lab-device.sh
source scripts/lab-device.sh
RUNE_DIR=arms/rune
SRC="$RUNE_DIR/.rune-src"
BUNDLE_ID="com.jkrumm.basaltlab.rune.hello"
work=""
# Rune's bundler runs cargo from here, not from $RUNE_DIR: select the pinned toolchain by hand.
RUSTUP_TOOLCHAIN="$(sed -nE 's/^channel = "(.*)"/\1/p' "$RUNE_DIR/rust-toolchain.toml")"
export RUSTUP_TOOLCHAIN

rev() { sed -nE 's/^rune = \{ git = "[^"]+", rev = "([0-9a-f]{40})".*/\1/p' "$RUNE_DIR/Cargo.toml"; }

src() {
  local r; r="$(rev)"
  [ -n "$r" ] || { echo "rune-ios: no rune rev in $RUNE_DIR/Cargo.toml" >&2; exit 1; }
  if [ ! -d "$SRC/.git" ]; then
    git clone --quiet --filter=blob:none https://github.com/anomalyco/rune "$SRC"
  fi
  git -C "$SRC" fetch --quiet origin "$r" 2>/dev/null || git -C "$SRC" fetch --quiet origin dev
  git -C "$SRC" checkout --quiet --detach "$r"
}

install() {
  local dev dd stub profile identity app
  src
  dev="$(device_id)"
  work="$(mktemp -d "${TMPDIR:-/tmp}/rune-ios.XXXXXX")"
  trap 'rm -rf "${work:-}"; rm -f "${KEY_FILE:-}"' EXIT
  paid_signing_setup # TEAM_ID, SIGNING_ARGS, KEY_FILE

  # 1. a profile for the bundle id: build the stub, which registers the App ID and the device.
  mkdir -p "$work/stub"
  cp "$RUNE_DIR/hello/ios/project.yml" "$RUNE_DIR/hello/ios/Stub.swift" "$work/stub/"
  (cd "$work/stub" && xcodegen generate --quiet)
  dd="$work/dd"
  xcodebuild -project "$work/stub/profilestub.xcodeproj" -scheme profilestub -configuration Debug -derivedDataPath "$dd" \
    -destination "id=$dev" "${SIGNING_ARGS[@]}" DEVELOPMENT_TEAM="$TEAM_ID" build >"$work/stub.log" 2>&1 \
    || { tail -n 40 "$work/stub.log" >&2; exit 1; }
  stub="$dd/Build/Products/Debug-iphoneos/profilestub.app"
  profile="$stub/embedded.mobileprovision"
  security cms -D -i "$profile" >"$work/profile.plist"
  plutil -extract Entitlements xml1 -o "$work/ent.plist" "$work/profile.plist"
  identity="$(codesign -dvv "$stub" 2>&1 | sed -nE 's/^Authority=(Apple Development: .*)$/\1/p' | head -n 1)"
  [ -n "$identity" ] || { echo "rune-ios: no Apple Development identity on the stub" >&2; exit 1; }

  # 2. the Rune binary, bundled and signed with that profile by Rune's own script.
  "$SRC/scripts/ios-app" --manifest-path "$PWD/$RUNE_DIR/Cargo.toml" -p hello --bin hello \
    --name BasaltLabRuneHello --display-name "Rune hello" --bundle-id "$BUNDLE_ID" \
    --target device --release --features tooling --sign "$identity" \
    --provisioning-profile "$profile" --entitlements "$work/ent.plist" --out "$PWD/$RUNE_DIR/target/ios-app"
  app="$RUNE_DIR/target/ios-app/BasaltLabRuneHello.app"
  [ -d "$app" ] || { echo "rune-ios: no $app" >&2; exit 1; }

  # 3. install and verify.
  xcrun devicectl device install app --device "$dev" "$app"
  xcrun devicectl device info apps --device "$dev" | rg -c 'rune.hello' || true
}

case "${1:-}" in
  src) src ;;
  install) install ;;
  *) echo "usage: scripts/rune-ios.sh src|install" >&2; exit 2 ;;
esac
