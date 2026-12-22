#!/usr/bin/env bash
# dataset-phone.sh: the fetched dataset (manifest.json and images/) into <App Group>/dataset on the paired iPhone, which the
# three iPhone arms share (make dataset-phone). An arm of the group has to be installed: it is what puts the group there.
# devicectl skips files that have not changed. A phone that is away is a note and exit 0; a failed copy exits 1.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lab-env.sh
source "$here/lab-env.sh"

status="$("$here/ios-device.sh" status || true)"
if [[ "$status" != reachable ]]; then
  echo "dataset-phone: skipped, $status"
  exit 0
fi

source="${BASALT_LAB_HOME:-$HOME/BasaltLab}/dataset"
for need in manifest.json images; do
  [[ -e "$source/$need" ]] || { echo "dataset-phone: $source/$need is missing: run make dataset-fetch" >&2; exit 1; }
done

# The copy runs in the Apple slot, one path at a time so that nothing else beside them (the image lists) travels.
udid="$("$here/ios-device.sh" udid)"
for part in manifest.json images; do
  "$here/apple-slot" xcrun devicectl device copy to --device "$udid" \
    --domain-type appGroupDataContainer --domain-identifier group.com.jkrumm.basaltlab \
    --source "$source/$part" --destination "dataset/$part"
done
echo "dataset-phone: $source is in the group's dataset/"
