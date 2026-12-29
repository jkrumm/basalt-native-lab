#!/usr/bin/env bash
# nsh-build.sh release|device|unsigned|sim <arm id>: an app of the Native Shell arm (arms/nsh), packaged by the pinned CLI. A
# `-hello` id is the floor twin: the same shell from arms/nsh/twin, with empty pages and no core.
#   release   the ad-hoc signed Mac app at app_path; delivery stamps and signs it
#   unsigned  the iPhone app at app_path, unsigned
#   sim       the iPhone app for the simulator, in sim/ beside app_path's directory. Never measured, so thin LTO: the
#             release runner's fat LTO over one codegen unit is a single 4.7 GiB rustc, thin over 16 peaks at 2 GiB
#   device    the same, stamped with LAB_VERSION and LAB_SHA and development signed. Its profile comes from a throwaway stub
#             build, and with it the entitlements: the stub asks for the App Group, so the App ID has to hold it
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
root="$PWD"
usage() { echo "usage: scripts/nsh-build.sh release|device|unsigned|sim <arm id>" >&2; exit 2; }
[[ $# == 2 ]] || usage
verb="$1" arm="$2"
app="$(scripts/arms.sh app "$arm")"
id="$(scripts/arms.sh bundle "$arm")"
case "$arm" in *-hello) dir=arms/nsh/twin ;; *) dir=arms/nsh/app ;; esac

package() { # <macos|ios> [flags..]
  local target="$1" out
  shift
  out="$(dirname "$app")"
  rm -rf "$out"
  scripts/apple-slot --build sh -c 'cd "$1" && shift && exec "$@"' sh "$dir" \
    "$root/scripts/nsh.sh" package --target "$target" --id "$id" -o "$out" "$@"
  [[ -d "$app" ]] || { echo "nsh-build: nsh left no $app" >&2; exit 1; }
  # The Reader's corpus ships in the app, as in every arm; the twins have no pages. Before any signature.
  if [[ "$dir" == arms/nsh/app ]]; then
    local resources="$app"
    [[ "$target" != macos ]] || resources="$app/Contents/Resources"
    cp -R dataset/reader "$resources/reader"
    [[ "$target" != macos ]] || codesign --force --sign - --preserve-metadata=entitlements,flags "$app"
  fi
}

# Runs inside the Apple slot: profile, identity, stamp, signature.
sign_ios() {
  # shellcheck source=lab-env.sh
  source scripts/lab-env.sh
  # shellcheck source=lab-device.sh
  source scripts/lab-device.sh
  local stub identity
  # `work` is global: the EXIT trap runs after this function returned.
  work="$(mktemp -d "${TMPDIR:-/tmp}/nsh-ios.XXXXXX")"
  trap 'rm -rf "${work:-}"; rm -f "${KEY_FILE:-}"' EXIT
  paid_signing_setup # TEAM_ID, SIGNING_ARGS, KEY_FILE
  mkdir "$work/stub"
  cp arms/nsh/ios-stub/Stub.swift "$work/stub/"
  sed "s/__BUNDLE_ID__/$id/" arms/nsh/ios-stub/project.yml >"$work/stub/project.yml"
  # Xcode signs a stub that asks for no entitlement with the wildcard profile, which carries no App Group. The twin reads
  # no photos, so its App ID has no group.
  local group=""
  if [[ "$arm" != *-hello ]]; then
    group=group.com.jkrumm.basaltlab
    printf '    entitlements:\n      path: Stub.entitlements\n      properties:\n        com.apple.security.application-groups: [%s]\n' \
      "$group" >>"$work/stub/project.yml"
  fi
  (cd "$work/stub" && xcodegen generate --quiet)
  xcodebuild -project "$work/stub/profilestub.xcodeproj" -scheme profilestub -derivedDataPath "$work/dd" \
    -destination generic/platform=iOS "${SIGNING_ARGS[@]}" DEVELOPMENT_TEAM="$TEAM_ID" build >"$work/stub.log" 2>&1 ||
    { tail -n 40 "$work/stub.log" >&2; exit 1; }
  stub="$work/dd/Build/Products/Debug-iphoneos/profilestub.app"
  security cms -D -i "$stub/embedded.mobileprovision" >"$work/profile.plist"
  plutil -extract Entitlements xml1 -o "$work/ent.plist" "$work/profile.plist"
  if [[ -n "$group" ]] && ! grep -qF "<string>$group</string>" "$work/ent.plist"; then
    echo "nsh-build: the profile of $id does not carry $group (the App ID needs it in the developer portal)" >&2
    exit 1
  fi
  identity="$(codesign -dvv "$stub" 2>&1 | sed -nE 's/^Authority=(Apple Development: .*)$/\1/p' | head -n 1)"
  [[ -n "$identity" ]] || { echo "nsh-build: no Apple Development identity on the stub" >&2; exit 1; }
  cp "$stub/embedded.mobileprovision" "$app/embedded.mobileprovision"
  plutil -replace LabSha -string "$LAB_SHA" "$app/Info.plist"
  codesign --force --sign "$identity" --entitlements "$work/ent.plist" "$app"
  codesign --verify --strict "$app"
}

case "$verb" in
  release) package macos --sign - ;;
  unsigned) package ios ;;
  sim)
    app="$(dirname "$(dirname "$app")")/sim/$(basename "$app")"
    export CARGO_PROFILE_RUNNER_LTO=thin CARGO_PROFILE_RUNNER_CODEGEN_UNITS=16
    package ios-simulator
    ;;
  device)
    : "${LAB_VERSION:?nsh-build: LAB_VERSION is not set}" "${LAB_SHA:?nsh-build: LAB_SHA is not set}"
    package ios --app-version "$LAB_VERSION"
    scripts/apple-slot scripts/nsh-build.sh _sign "$arm"
    ;;
  _sign) sign_ios ;;
  *) usage ;;
esac
