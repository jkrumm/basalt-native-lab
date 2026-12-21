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
