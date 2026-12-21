# shellcheck shell=bash
# Sourced by build.sh and notarize.sh (and scripts/tauri-spike.sh). The credential helpers live in scripts/apple-credentials.sh.
# shellcheck source=../../scripts/apple-credentials.sh
source "$(cd "$(dirname "${BASH_SOURCE[0]}")/../../scripts" && pwd)/apple-credentials.sh"
