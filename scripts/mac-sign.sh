#!/usr/bin/env bash
# mac-sign.sh <app>: Developer ID sign a built Mac app, then prove it with verify-signature.sh --developer-id.
# Hardened Runtime and a secure timestamp on every piece; nested code first (frameworks, helper apps, XPC services,
# dylibs, other Mach-O files), the app last, never --deep. A piece keeps the entitlements it already carries, minus
# get-task-allow, which notarization refuses. The identity and team come through scripts/apple-credentials.sh
# (secrets-run, never op). Run it inside the Apple slot or beside it: it holds no build state.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
app="${1:?usage: mac-sign.sh <app>}"
[[ -d "$app/Contents" ]] || { echo "mac-sign: no app at $app" >&2; exit 1; }
# shellcheck source=apple-credentials.sh
. "$here/apple-credentials.sh"

unlock_signing_keychain
resolve_developer_id
work="$(mktemp -d "${TMPDIR:-/tmp}/lab-sign.XXXXXX")"
trap 'rm -rf "$work"' EXIT

xattr -cr "$app"

sign() { # <path>
  local path="$1" ents="$work/ents.plist"
  rm -f "$ents"
  if codesign -d --entitlements - --xml "$path" >"$ents" 2>/dev/null && grep -q '<plist' "$ents"; then
    /usr/libexec/PlistBuddy -c "Delete :com.apple.security.get-task-allow" "$ents" >/dev/null 2>&1 || true
    codesign --force --options runtime --timestamp --sign "$IDENTITY" --entitlements "$ents" "$path"
  else
    codesign --force --options runtime --timestamp --sign "$IDENTITY" "$path"
  fi
}

while IFS= read -r item; do
  sign "$item"
done < <("$here/verify-signature.sh" --list "$app")
sign "$app"

"$here/verify-signature.sh" "$app" --developer-id
