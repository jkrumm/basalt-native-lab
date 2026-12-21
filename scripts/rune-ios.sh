#!/usr/bin/env bash
# Rune hello on the paired iPhone: profile -> bundle -> install -> verify. Run it inside the Apple slot.
#   scripts/rune-ios.sh src       clone Rune at the pinned rev into arms/rune/.rune-src (its scripts/ios-app is the bundler)
#   scripts/rune-ios.sh install   build the device binary, sign it, devicectl install, print the apps count
# Environment (never tracked): APPLE_DEV_ITEM = the secrets reference of the team-wide Apple developer item,
# also read from arms/rune/.local.env. RUNE_DEVICE = a devicectl identifier (default: the one paired physical iPhone).
set -euo pipefail
cd "$(dirname "$0")/.."
RUNE_DIR=arms/rune
work=""
SRC="$RUNE_DIR/.rune-src"
BUNDLE_ID="com.jkrumm.basaltlab.rune.hello"
[ -f "$RUNE_DIR/.local.env" ] && . "$RUNE_DIR/.local.env"
export PATH="$HOME/.cargo/bin:$PATH"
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

device_id() {
  [ -z "${RUNE_DEVICE:-}" ] || { printf '%s\n' "$RUNE_DEVICE"; return; }
  local json ids count
  json="$(mktemp)"
  xcrun devicectl list devices --json-output "$json" >/dev/null 2>&1 || true
  ids="$(jq -r '.result.devices[]? | select(.hardwareProperties.reality == "physical" and .hardwareProperties.platform == "iOS"
    and .connectionProperties.pairingState == "paired" and .connectionProperties.tunnelState != "unavailable") | .identifier' "$json")"
  rm -f "$json"
  count="$(printf '%s' "$ids" | grep -c . || true)"
  [ "$count" = 1 ] || { echo "rune-ios: $count reachable paired iPhones; set RUNE_DEVICE" >&2; exit 1; }
  printf '%s\n' "$ids"
}

# The App Store Connect key as xcodebuild wants it: real newlines, 64-character body lines (1Password flattens them).
pem_normalize() {
  local value label body
  value="$(printf '%s' "$1" | sed 's/\\n/ /g' | tr -s '[:space:]' ' ')"
  label="$(printf '%s' "$value" | sed -nE 's/^ *-----BEGIN ([A-Z0-9 ]+)----- .*/\1/p')"
  if [ -z "$label" ]; then printf '%s\n' "$1"; return; fi
  body="$(printf '%s' "$value" | sed -E "s/^ *-----BEGIN $label----- *//; s/ *-----END $label----- *\$//" | tr -d '[:space:]')"
  printf -- '-----BEGIN %s-----\n%s\n-----END %s-----\n' "$label" "$(printf '%s' "$body" | fold -w 64)" "$label"
}
field() { secrets-run read "$APPLE_DEV_ITEM/$1"; }

install() {
  : "${APPLE_DEV_ITEM:?set APPLE_DEV_ITEM (secrets reference of the Apple developer item), or put it in $RUNE_DIR/.local.env}"
  local dev team key_file key_id issuer dd stub profile identity app
  src
  dev="$(device_id)"
  team="$(field team-id)"
  work="$(mktemp -d "${TMPDIR:-/tmp}/rune-ios.XXXXXX")"
  key_file="$work/asc.p8"
  trap 'rm -rf "${work:-}"' EXIT
  (umask 077; pem_normalize "$(field asc-key-p8)" >"$key_file")
  key_id="$(field asc-key-id)"
  issuer="$(field asc-issuer-id)"

  # 1. a profile for the bundle id: build the stub, which registers the App ID and the device.
  mkdir -p "$work/stub"
  cp "$RUNE_DIR/hello/ios/project.yml" "$RUNE_DIR/hello/ios/Stub.swift" "$work/stub/"
  (cd "$work/stub" && xcodegen generate --quiet)
  dd="$work/dd"
  xcodebuild -project "$work/stub/profilestub.xcodeproj" -scheme profilestub -configuration Debug -derivedDataPath "$dd" \
    -destination "id=$dev" -allowProvisioningUpdates -authenticationKeyPath "$key_file" \
    -authenticationKeyID "$key_id" -authenticationKeyIssuerID "$issuer" DEVELOPMENT_TEAM="$team" build >"$work/stub.log" 2>&1 \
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
