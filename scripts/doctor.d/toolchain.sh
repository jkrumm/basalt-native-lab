#!/usr/bin/env bash
# Toolchain prerequisites of every arm on the dev host (nl-spike-toolchain). One line per finding; exit 1 if any is missing.
set -u
here="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
# shellcheck source=../lab-env.sh
source "$here/scripts/lab-env.sh"
# shellcheck source=../lab-device.sh
source "$here/scripts/lab-device.sh"
cd "$here" || exit 1 # rustup resolves the pinned toolchain (rust-toolchain.toml) from here
rc=0
fail() { echo "toolchain: $*"; rc=1; }

# The uniffi version of the hello core (docs/spikes/toolchain.md): the installed bindgen must match it. core/ffi generates with its own bin.
UNIFFI_VERSION=0.32

if command -v rustup >/dev/null 2>&1; then
  installed="$(rustup target list --installed 2>/dev/null)"
  for t in aarch64-apple-darwin aarch64-apple-ios aarch64-apple-ios-sim; do
    grep -qx "$t" <<<"$installed" || fail "rust target $t missing (rustup target add $t)"
  done
else
  fail "rustup not on PATH"
fi
if command -v uniffi-bindgen >/dev/null 2>&1; then
  v="$(uniffi-bindgen --version 2>/dev/null)"
  [[ "$v" == *" $UNIFFI_VERSION."* ]] || fail "uniffi-bindgen is '$v', want $UNIFFI_VERSION.x (cargo install --locked uniffi@$UNIFFI_VERSION.0 --features cli)"
else
  fail "uniffi-bindgen missing (cargo install --locked uniffi@$UNIFFI_VERSION.0 --features cli)"
fi
command -v cargo-nextest >/dev/null 2>&1 || fail "cargo-nextest missing (brew install cargo-nextest)"
command -v xcodegen >/dev/null 2>&1 || fail "xcodegen missing (brew install xcodegen)"
command -v tokei >/dev/null 2>&1 || fail "tokei missing (cargo install --locked tokei)"
command -v sccache >/dev/null 2>&1 || fail "sccache missing (brew install sccache)"
command -v jq >/dev/null 2>&1 || fail "jq missing (brew install jq)"
if [[ -r "$LAB_ENV_FILE" ]]; then
  lab_env_get APPLE_LOCK >/dev/null || fail "$LAB_ENV_FILE has no APPLE_LOCK=<path> line"
else
  fail "$LAB_ENV_FILE missing: it holds APPLE_LOCK=<the host's shared Apple lock path>"
fi
# A report, no failure: the phone leaves the house with its owner, and a red doctor holds every Issue of the repo, Mac and web ones too.
# What needs the phone (deploy, arm-device, the iPhone runner) asks device_id itself and stops there.
device_id >/dev/null 2>&1 || echo "toolchain: no single reachable paired iPhone, iPhone builds and runs wait for it (xcrun devicectl list devices)"
[[ "$rc" == 0 ]] && echo "toolchain: ok"
exit "$rc"
