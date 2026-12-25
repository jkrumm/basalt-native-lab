#!/usr/bin/env bash
# The iPhone bundle of the Rune arm, with Rune's own bundler (scripts/ios-app, from a clone at the pinned rev).
#   scripts/rune-ios.sh src                      clone Rune at the pinned rev into arms/rune/.rune-src
#   scripts/rune-ios.sh unsigned [package]       the device bundle without signing, and  debug [package]  the debug device
#                                                binary alone: the two builds of scripts/kpi-build.sh
#   scripts/rune-ios.sh sim|device [package]     build (in a factory slot), then bundle and sign (in apple-slot; only the
#                                                device signing takes the Apple slot):
#                                                arms/rune/target/ios-<sim|device>/<name>.app (default package lab-rune)
# The compile runs before the Apple slot is taken, so a compile does not hold the Apple slot, delivery's own included
# (scripts/ios-deploy.sh runs the recipe outside the slot). device signs for the paired iPhone's team, the app with the App
# Group of the photos (its twin has none); the device and the credentials resolve at run time through scripts/lab-device.sh and none is tracked. LAB_VERSION and LAB_SHA stamp the bundle.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
root="$PWD"
# shellcheck source=lab-env.sh
source scripts/lab-env.sh
# shellcheck source=lab-device.sh
source scripts/lab-device.sh
RUNE_DIR=arms/rune
SRC="$RUNE_DIR/.rune-src"
# Rune's bundler runs cargo from the repo root, not from $RUNE_DIR: select the pinned toolchain by hand.
RUSTUP_TOOLCHAIN="$(sed -nE 's/^channel = "(.*)"/\1/p' "$RUNE_DIR/rust-toolchain.toml")"
export RUSTUP_TOOLCHAIN PATH="$HOME/.cargo/bin:$PATH" IPHONEOS_DEPLOYMENT_TARGET=15.0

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

# bundle <sim|device> <package>: the already built binary into an .app; runs inside the Apple slot.
bundle() {
  local mode="$1" pkg="$2" name id triple out app
  case "$pkg" in
    lab-rune) name="Basalt Lab Rune" id="com.jkrumm.basaltlab.rune.ios" ;;
    lab-rune-hello) name="Basalt Lab Hello Rune" id="com.jkrumm.basaltlab.rune.hello" ;;
    *) echo "rune-ios: unknown package $pkg" >&2; exit 2 ;;
  esac
  triple=aarch64-apple-ios-sim
  [ "$mode" = device ] && triple=aarch64-apple-ios
  out="$root/$RUNE_DIR/target/ios-$mode"
  local target="$mode"
  if [ "$mode" = unsigned ]; then triple=aarch64-apple-ios out="$root/$RUNE_DIR/target/ios-device" target=device; fi
  src
  local -a args=(--manifest-path "$root/$RUNE_DIR/Cargo.toml" -p "$pkg" --bin "$pkg" --name "$name" --bundle-id "$id"
    --binary "$root/$RUNE_DIR/target/$triple/release/$pkg" --target "$target" --release
    --deployment-target "$IPHONEOS_DEPLOYMENT_TARGET" --version "${LAB_VERSION:-0.1.0}" --out "$out" --no-sign)
  "$SRC/scripts/ios-app" "${args[@]}"
  app="$out/$name.app"
  [ -d "$app" ] || { echo "rune-ios: no $app" >&2; exit 1; }
  rm -rf "$app/reader"
  [ "$pkg" != lab-rune ] || cp -R "$root/dataset/reader" "$app/reader"
  /usr/libexec/PlistBuddy -c "Add :LabSha string ${LAB_SHA:-dev}" "$app/Info.plist"
  if [ "$mode" = unsigned ]; then
    echo "rune-ios: $app"
    return
  fi
  if [ "$mode" = sim ]; then
    codesign --force --sign - --timestamp=none "$app"
    echo "rune-ios: $app"
    return
  fi

  # A profile for the bundle id, the app's with the App Group: a throwaway stub build registers the App ID and fetches it.
  local dev dd stub profile identity
  work="$(mktemp -d "${TMPDIR:-/tmp}/rune-ios.XXXXXX")"
  trap 'rm -rf "${work:-}"; rm -f "${KEY_FILE:-}"' EXIT
  dev="$(device_id)"
  paid_signing_setup # TEAM_ID, SIGNING_ARGS, KEY_FILE
  mkdir -p "$work/stub"
  cp "$RUNE_DIR/ios/Stub.swift" "$work/stub/"
  sed "s/__BUNDLE_ID__/$id/" "$RUNE_DIR/ios/project.yml" >"$work/stub/project.yml"
  # The floor twin opens no data, so it asks for no App Group, which its App ID does not have.
  if [ "$pkg" = lab-rune-hello ]; then sed -i '' '/^    entitlements:/,/application-groups/d' "$work/stub/project.yml"; fi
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
  cp "$profile" "$app/embedded.mobileprovision"
  codesign --force --sign "$identity" --entitlements "$work/ent.plist" "$app"
  codesign --verify --strict "$app"
  echo "rune-ios: $app"
}

mode="${1:-}"
pkg="${2:-lab-rune}"
case "$mode" in
  src) src ;;
  debug) scripts/rune-cargo.sh build -p "$pkg" --target aarch64-apple-ios ;;
  sim|device|unsigned)
    triple=aarch64-apple-ios-sim
    [ "$mode" != sim ] && triple=aarch64-apple-ios
    scripts/rune-cargo.sh build --release -p "$pkg" --target "$triple"
    slot=(--build)
    [ "$mode" = device ] && slot=()
    exec scripts/apple-slot "${slot[@]+"${slot[@]}"}" "$0" _bundle "$mode" "$pkg"
    ;;
  _bundle) bundle "$2" "$3" ;;
  *) echo "usage: scripts/rune-ios.sh src | sim|device|unsigned|debug [package]" >&2; exit 2 ;;
esac
