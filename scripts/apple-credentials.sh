# shellcheck shell=bash
# shellcheck disable=SC2034  # the variables are read by the scripts that source this file
# Sourced by the signing, notarizing and delivery scripts: the Apple team id, the App Store Connect key for notarytool
# and the signing keychain. Callers `set -euo pipefail` first and own the temp-file cleanup (an EXIT trap on $ASC_KEY_FILE).
# Provenance: adapted from the public ntfy-mac release scripts (scripts/apple-credentials.sh); the keychain is found by
# its name suffix instead of being named, and the profile checks are dropped.
#
# Each value comes from its environment variable (CI) or, on the dev host, from the apple-developer 1Password item through
# `secrets-run` (never bare `op`: it hangs on a biometric prompt). No key material reaches argv or a log: notarytool takes
# the key as a file path. The only secret on argv is the signing keychain's unlock password, which `security` takes only as -p.
#   APPLE_TEAM_ID  ASC_KEY_P8  ASC_KEY_ID  ASC_ISSUER_ID

APPLE_DEV_ITEM="op://mini/apple-developer"

# apple_field <ENV_NAME> <1password-field>: the value, environment first, secrets-run second.
apple_field() {
  local env_name="$1" field="$2" value="${!1:-}"
  if [[ -n "$value" ]]; then
    printf '%s' "$value"
    return
  fi
  if command -v secrets-run >/dev/null 2>&1; then
    secrets-run read "$APPLE_DEV_ITEM/$field" 2>/dev/null && return
  fi
  echo "missing $env_name: set it or seed $APPLE_DEV_ITEM/$field for secrets-run" >&2
  return 1
}

# 1Password flattens the newlines of the .p8 into spaces, and a CI secret can carry a literal \n: rebuild a PEM notarytool reads.
pem_normalize() {
  local value label body
  value="$(printf '%s' "$1" | sed 's/\\n/ /g' | tr -s '[:space:]' ' ')"
  label="$(printf '%s' "$value" | sed -nE 's/^ *-----BEGIN ([A-Z0-9 ]+)----- .*/\1/p')"
  if [[ -z "$label" ]]; then
    printf '%s\n' "$1"
    return
  fi
  body="$(printf '%s' "$value" | sed -E "s/^ *-----BEGIN $label----- *//; s/ *-----END $label----- *\$//" | tr -d '[:space:]')"
  printf -- '-----BEGIN %s-----\n%s\n-----END %s-----\n' "$label" "$(printf '%s' "$body" | fold -w 64)" "$label"
}

# The signing keychain: SIGNING_KEYCHAIN, else the first user keychain named *-signing.keychain-db (no name committed).
signing_keychain() {
  if [[ -n "${SIGNING_KEYCHAIN:-}" ]]; then
    printf '%s' "$SIGNING_KEYCHAIN"
    return
  fi
  security list-keychains -d user | tr -d ' "' | grep -m1 -- '-signing\.keychain-db$' || true
}

# A reboot leaves the keychain locked: unlock it when both it and its password file exist.
unlock_signing_keychain() {
  local keychain
  keychain="$(signing_keychain)"
  local pass_file="${SIGNING_KEYCHAIN_PASS_FILE:-$HOME/.local/state/apple-developer/signing-keychain.pass}"
  [[ -r "$pass_file" && -e "$keychain" ]] || return 0
  security unlock-keychain -p "$(cat "$pass_file")" "$keychain"
}

# Sets TEAM.
load_team() {
  TEAM="$(apple_field APPLE_TEAM_ID team-id)" || return 1
}

# Sets IDENTITY: the SHA-1 of the team's Developer ID Application certificate (with its private key).
resolve_developer_id() {
  load_team || return 1
  IDENTITY="$(security find-identity -v -p codesigning \
    | awk -v team="($TEAM)" '/Developer ID Application:/ && index($0, team) { print $2; exit }')"
  [[ -n "$IDENTITY" ]] || { echo "no Developer ID Application identity for the team in the keychain search list" >&2; return 1; }
}

# Sets ASC_KEY_FILE (0600 temp PEM; the caller removes it), ASC_KEY_ID, ASC_ISSUER_ID.
load_notary_credentials() {
  local key
  key="$(apple_field ASC_KEY_P8 asc-key-p8)" || return 1
  ASC_KEY_ID="$(apple_field ASC_KEY_ID asc-key-id)" || return 1
  ASC_ISSUER_ID="$(apple_field ASC_ISSUER_ID asc-issuer-id)" || return 1
  ASC_KEY_FILE="$(mktemp "${TMPDIR:-/tmp}/lab-asc-key.XXXXXX")"
  chmod 600 "$ASC_KEY_FILE"
  pem_normalize "$key" >"$ASC_KEY_FILE"
}
