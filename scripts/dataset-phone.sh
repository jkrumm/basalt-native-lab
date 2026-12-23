#!/usr/bin/env bash
# dataset-phone.sh: the fetched dataset (manifest.json and images/) into <App Group>/Library/dataset on the paired iPhone, which the
# three iPhone arms share (make dataset-phone). An arm of the group has to be installed: it is what puts the group there.
# devicectl refuses a destination at the container root, so the dataset sits under Library/.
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

# the same places make dataset-fetch writes: a named LAB_DATASET_DIR holds the images and its own manifest
home="${BASALT_LAB_HOME:-$HOME/BasaltLab}/dataset"
images="${LAB_DATASET_DIR:-$home/images}"
manifest="$home/manifest.json"
[[ -z "${LAB_DATASET_DIR:-}" ]] || manifest="$images/manifest.json"
for need in "$manifest" "$images"; do
  [[ -e "$need" ]] || { echo "dataset-phone: $need is missing: run make dataset-fetch" >&2; exit 1; }
done

# The copy runs in the Apple slot, one path at a time so that nothing else beside them (the image lists) travels.
udid="$("$here/ios-device.sh" udid)"
for source in "$manifest" "$images"; do
  part=manifest.json
  [[ "$source" != "$images" ]] || part=images
  "$here/apple-slot" xcrun devicectl device copy to --device "$udid" \
    --domain-type appGroupDataContainer --domain-identifier group.com.jkrumm.basaltlab \
    --source "$source" --destination "Library/dataset/$part"
done
echo "dataset-phone: $images and $manifest are in the group's Library/dataset/"
