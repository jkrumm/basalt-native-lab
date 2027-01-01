# shellcheck shell=bash
# Sourced by the lab's device steps. The paired iPhone and the headless signing setup, both resolved at run time; neither the
# device id nor the team id is ever tracked.
#   BASALT_LAB_DEVICE_ID   devicectl identifier or UDID (default: the one paired physical iPhone that is reachable)
# Needs scripts/lab-env.sh sourced first.

# One paired, physical iOS device whose tunnel is not unavailable (an idle tunnel comes up on first use), else an error.
device_id() {
  if [[ -n "${BASALT_LAB_DEVICE_ID:-}" ]]; then printf '%s\n' "$BASALT_LAB_DEVICE_ID"; return; fi
  local json ids count
  json="$(mktemp)"
  xcrun devicectl list devices --json-output "$json" >/dev/null 2>&1 || true
  ids="$(jq -r '.result.devices[]? | select(.hardwareProperties.reality == "physical" and .hardwareProperties.platform == "iOS"
    and .connectionProperties.pairingState == "paired" and .connectionProperties.tunnelState != "unavailable") | .identifier' "$json" 2>/dev/null)"
  rm -f "$json"
  count="$(printf '%s' "$ids" | grep -c . || true)"
  if [[ "$count" != 1 ]]; then
    echo "found $count reachable paired iPhones (xcrun devicectl list devices); set BASALT_LAB_DEVICE_ID=<identifier>" >&2
    return 1
  fi
  printf '%s\n' "$ids"
}

# Sets TEAM_ID, SIGNING_ARGS (xcodebuild flags) and KEY_FILE (a 0600 temp file the caller removes). Credentials come through
# spikes/delivery/lib.sh (secrets-run, never op); only the file path, the key id and the issuer id reach argv.
paid_signing_setup() {
  local here key key_id issuer
  here="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
  # shellcheck source=../spikes/delivery/lib.sh
  source "$here/spikes/delivery/lib.sh"
  TEAM_ID="$(apple_field APPLE_TEAM_ID team-id)" || return 1
  key="$(apple_field ASC_KEY_P8 asc-key-p8)" || return 1
  key_id="$(apple_field ASC_KEY_ID asc-key-id)" || return 1
  issuer="$(apple_field ASC_ISSUER_ID asc-issuer-id)" || return 1
  KEY_FILE="$(mktemp "${TMPDIR:-/tmp}/lab-asc-key.XXXXXX")"
  chmod 600 "$KEY_FILE"
  pem_normalize "$key" >"$KEY_FILE"
  SIGNING_ARGS=(-allowProvisioningUpdates -authenticationKeyPath "$KEY_FILE" -authenticationKeyID "$key_id" -authenticationKeyIssuerID "$issuer")
}

# Signs a built iPhone app that no Xcode project made: sign_with_stub <bundle id> <.app> <App Group or "">. Profile,
# entitlements and identity come from a throwaway stub build (arms/nsh/ios-stub), which registers the App ID. Xcode signs a
# stub that asks for no entitlement with the wildcard profile, which carries no App Group. Runs in the Apple slot, from the
# repo root, and sets the shell's EXIT trap.
sign_with_stub() {
  local id="$1" app="$2" group="$3" stub identity
  # `work` is global: the EXIT trap runs after this function returned.
  work="$(mktemp -d "${TMPDIR:-/tmp}/lab-sign.XXXXXX")"
  trap 'rm -rf "${work:-}"; rm -f "${KEY_FILE:-}"' EXIT
  paid_signing_setup || return 1
  mkdir "$work/stub"
  cp arms/nsh/ios-stub/Stub.swift "$work/stub/"
  sed "s/__BUNDLE_ID__/$id/" arms/nsh/ios-stub/project.yml >"$work/stub/project.yml"
  if [[ -n "$group" ]]; then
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
    echo "lab-device: the profile of $id does not carry $group (the App ID needs it in the developer portal)" >&2
    exit 1
  fi
  # A wildcard profile names no app: the signature has to.
  plutil -replace application-identifier -string "$(plutil -extract TeamIdentifier.0 raw "$work/profile.plist").$id" "$work/ent.plist"
  identity="$(codesign -dvv "$stub" 2>&1 | sed -nE 's/^Authority=(Apple Development: .*)$/\1/p' | head -n 1)"
  [[ -n "$identity" ]] || { echo "lab-device: no Apple Development identity on the stub" >&2; exit 1; }
  cp "$stub/embedded.mobileprovision" "$app/embedded.mobileprovision"
  codesign --force --sign "$identity" --entitlements "$work/ent.plist" "$app"
  codesign --verify --strict "$app"
}
