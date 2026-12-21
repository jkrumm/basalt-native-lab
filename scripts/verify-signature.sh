#!/usr/bin/env bash
# verify-signature.sh <app> [--developer-id | --release] | --list <app>
# Provenance: adapted from the public ntfy-mac release scripts (scripts/verify-signature.sh).
#   (none)          codesign --verify --deep --strict; an ad-hoc signature passes as "not a release build"
#   --developer-id  Developer ID Application authority, the team's TeamIdentifier, Hardened Runtime, a secure timestamp
#                   and no get-task-allow, on the app and on every piece of nested code (frameworks, helper apps, XPC
#                   services, dylibs, other Mach-O files)
#   --release       --developer-id plus a stapled ticket (stapler validate) and Gatekeeper saying Notarized Developer ID
#   --list <app>    the nested code, deepest first, one path per line (mac-sign.sh signs in this order)
# The expected team comes from APPLE_TEAM_ID or secrets-run (scripts/apple-credentials.sh). Any failure exits non-zero.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# nested_code <app>: bundles and Mach-O files below Contents, children before parents.
nested_code() {
  local p
  while IFS= read -r p; do
    if [[ -d "$p" || "$(file -b "$p")" == *Mach-O* ]]; then
      printf '%s\n' "$p"
    fi
  done < <(find "$1/Contents" -depth \( -type d \( -name '*.framework' -o -name '*.app' -o -name '*.xpc' -o -name '*.appex' \) -o -type f \))
}

if [[ "${1:-}" == --list ]]; then
  nested_code "${2:?usage: verify-signature.sh --list <app>}"
  exit 0
fi

app="${1:?usage: verify-signature.sh <app> [--developer-id|--release]}"
mode="${2:-}"
case "$mode" in
  "" | --developer-id | --release) ;;
  *) echo "unknown option: $mode" >&2; exit 2 ;;
esac
[[ -d "$app" ]] || { echo "no app at $app" >&2; exit 1; }

failed=0
problem() {
  echo "verify-signature: $*" >&2
  failed=1
}

codesign --verify --deep --strict "$app" || { echo "verify-signature: codesign --verify failed for $app" >&2; exit 1; }

info="$(codesign -dvv "$app" 2>&1)"
if grep -q '^Signature=adhoc' <<<"$info"; then
  if [[ -z "$mode" ]]; then
    echo "verify-signature: ad-hoc signature verifies (not a release build)"
    exit 0
  fi
  echo "verify-signature: the app is ad-hoc signed, a Developer ID signature is required" >&2
  exit 1
fi

# shellcheck source=apple-credentials.sh
. "$here/apple-credentials.sh"
load_team

# check_code <path> <label>: the signature facts every piece of shipped code must have.
check_code() {
  local path="$1" label="$2" i ents
  i="$(codesign -dvv "$path" 2>&1)" || { problem "$label is not signed"; return; }
  ents="$(codesign -d --entitlements - --xml "$path" 2>/dev/null || true)"
  grep -q '^Authority=Developer ID Application:' <<<"$i" || problem "$label: Authority is not Developer ID Application"
  grep -q "^TeamIdentifier=$TEAM\$" <<<"$i" || problem "$label: TeamIdentifier is not the expected team"
  grep -Eq 'flags=0x[0-9a-f]+\(.*runtime' <<<"$i" || problem "$label: Hardened Runtime is off"
  grep -q '^Timestamp=' <<<"$i" || problem "$label: no secure timestamp"
  ! grep -q 'com.apple.security.get-task-allow' <<<"$ents" || problem "$label: get-task-allow is set (notarization refuses it)"
}

check_code "$app" "$(basename "$app")"
while IFS= read -r item; do
  check_code "$item" "${item#"$app"/}"
done < <(nested_code "$app")

if [[ "$mode" == --release ]]; then
  xcrun stapler validate "$app" >/dev/null || problem "no valid stapled notarization ticket"
  assessment="$(spctl --assess --type execute --verbose=4 "$app" 2>&1)" || problem "Gatekeeper rejects the app: $assessment"
  grep -q 'source=Notarized Developer ID' <<<"$assessment" || problem "Gatekeeper source is not Notarized Developer ID: $assessment"
fi

if [[ "$failed" != 0 ]]; then
  echo "verify-signature: FAILED for $app" >&2
  exit 1
fi
echo "verify-signature: ok ($([[ "$mode" == --release ]] && echo "Developer ID, notarized and stapled" || echo "Developer ID")) $app"
