#!/usr/bin/env bash
# Delivery prerequisites on the dev host: a Developer ID identity, the notary credentials, a reachable MacBook.
# Prints one line per finding and exits 1 if any is missing.
set -u
here="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
# shellcheck source=../../spikes/delivery/lib.sh
source "$here/spikes/delivery/lib.sh"
rc=0
fail() { echo "delivery: $*"; rc=1; }

unlock_signing_keychain 2>/dev/null
resolve_developer_id 2>/dev/null || fail "no Developer ID Application identity for the team"
apple_field ASC_KEY_ID asc-key-id >/dev/null 2>&1 || fail "no notary key id (secrets-run read $APPLE_DEV_ITEM/asc-key-id)"
command -v macbook-file >/dev/null 2>&1 || fail "macbook-file not on PATH"
if [[ -n "${MACBOOK_SSH:-}" ]]; then
  ssh -o BatchMode=yes -o ConnectTimeout=8 "$MACBOOK_SSH" true >/dev/null 2>&1 || fail "the MacBook does not answer over ssh"
else
  echo "delivery: MACBOOK_SSH not set, the MacBook reach is not checked"
fi
[[ "$rc" == 0 ]] && echo "delivery: ok"
exit "$rc"
