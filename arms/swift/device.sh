#!/usr/bin/env bash
# device.sh: the development-signed iPhone build of LabPhone for the paired iPhone (make swift-device, inside the Apple slot).
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$here/../.." && pwd)"
# shellcheck source=../../scripts/lab-env.sh
source "$root/scripts/lab-env.sh"
# shellcheck source=../../scripts/lab-device.sh
source "$root/scripts/lab-device.sh"

trap 'rm -f "${KEY_FILE:-}"' EXIT
paid_signing_setup
# A generic destination: the build needs no unlocked phone.
xcodebuild -quiet -project "$here/BasaltLab.xcodeproj" -scheme "${SCHEME:-LabPhone}" -configuration Release \
  -derivedDataPath "$here/build/dd" -destination "generic/platform=iOS" "${SIGNING_ARGS[@]}" \
  DEVELOPMENT_TEAM="$TEAM_ID" MARKETING_VERSION="${LAB_VERSION:-0.0.1}" LAB_SHA="${LAB_SHA:-dev}" build
