#!/usr/bin/env bash
# nsh-build.sh mac|ios: the Native Shell hello, packaged by the pinned CLI in a factory slot and signed in apple-slot.
#   mac   arms/nsh/hello/.nsh/out/*.app, Developer ID signed (scripts/mac-sign.sh)
#   ios   the same project for the paired iPhone, development signed with a profile a throwaway stub build fetches;
#         `device` installs it too
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
root="$PWD"
hello="$root/arms/nsh/hello"
name="Basalt Lab Hello nsh"
id=com.jkrumm.basaltlab.nsh.hello

package() { # <macos|ios> <out dir>
  rm -rf "$2"
  (cd "$hello" && "$root/scripts/apple-slot" --build "$root/scripts/nsh.sh" package --target "$1" -o "$2")
}

# Runs inside the Apple slot: profile, identity, signature, install.
sign_ios() { # <app> <install: 0|1>
  # shellcheck source=lab-env.sh
  source scripts/lab-env.sh
  # shellcheck source=lab-device.sh
  source scripts/lab-device.sh
  local app="$1" stub identity
  # `work` is global: the EXIT trap runs after this function returned.
  work="$(mktemp -d "${TMPDIR:-/tmp}/nsh-ios.XXXXXX")"
  trap 'rm -rf "${work:-}"; rm -f "${KEY_FILE:-}"' EXIT
  paid_signing_setup # TEAM_ID, SIGNING_ARGS, KEY_FILE
  mkdir "$work/stub"
  cp arms/nsh/ios-stub/Stub.swift "$work/stub/"
  sed "s/__BUNDLE_ID__/$id/" arms/nsh/ios-stub/project.yml >"$work/stub/project.yml"
  (cd "$work/stub" && xcodegen generate --quiet)
  xcodebuild -project "$work/stub/profilestub.xcodeproj" -scheme profilestub -derivedDataPath "$work/dd" \
    -destination generic/platform=iOS "${SIGNING_ARGS[@]}" DEVELOPMENT_TEAM="$TEAM_ID" build >"$work/stub.log" 2>&1 ||
    { tail -n 40 "$work/stub.log" >&2; exit 1; }
  stub="$work/dd/Build/Products/Debug-iphoneos/profilestub.app"
  security cms -D -i "$stub/embedded.mobileprovision" >"$work/profile.plist"
  plutil -extract Entitlements xml1 -o "$work/ent.plist" "$work/profile.plist"
  identity="$(codesign -dvv "$stub" 2>&1 | sed -nE 's/^Authority=(Apple Development: .*)$/\1/p' | head -n 1)"
  [[ -n "$identity" ]] || { echo "nsh-build: no Apple Development identity on the stub" >&2; exit 1; }
  cp "$stub/embedded.mobileprovision" "$app/embedded.mobileprovision"
  codesign --force --sign "$identity" --entitlements "$work/ent.plist" "$app"
  codesign --verify --strict "$app"
  [[ "$2" == 0 ]] || xcrun devicectl device install app --device "$(device_id)" "$app"
}

case "${1:-}" in
  mac)
    package macos "$hello/.nsh/out/mac"
    scripts/apple-slot scripts/mac-sign.sh "$hello/.nsh/out/mac/$name.app"
    ;;
  ios | device)
    package ios "$hello/.nsh/out/ios"
    install=0
    [[ "$1" != device ]] || install=1
    scripts/apple-slot "$0" _sign-ios "$hello/.nsh/out/ios/$name.app" "$install"
    ;;
  _sign-ios) sign_ios "$2" "$3" ;;
  *) echo "usage: scripts/nsh-build.sh mac|ios|device" >&2; exit 2 ;;
esac
