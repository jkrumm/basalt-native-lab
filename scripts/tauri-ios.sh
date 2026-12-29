#!/usr/bin/env bash
# tauri-ios.sh sim|device: the iPhone trial of the Tauri arm (arms/tauri/ios), with a subset of the dataset in the bundle.
#   sim     the simulator app, unsigned: scripts/apple-slot --build scripts/tauri-ios.sh sim
#   device  the development signed ipa, left in $XDG_STATE_HOME/basalt-lab/iphone-ready/tauri-ios.ipa:
#           scripts/apple-slot scripts/tauri-ios.sh device
# Xcode signs automatically with the App Store Connect key (scripts/lab-device.sh); the app asks for no capability.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$here/.." && pwd)"
# shellcheck source=lab-env.sh
source "$here/lab-env.sh"
# shellcheck source=lab-device.sh
source "$here/lab-device.sh"

mode="${1:-}"
case "$mode" in sim | device) ;; *) echo "usage: tauri-ios.sh sim|device" >&2; exit 2 ;; esac
export CARGO_BUILD_JOBS="${CARGO_BUILD_JOBS:-4}"
photos=500

export VITE_LAB_ABOUT="Tauri on wry, a trial and not a measured arm. $photos of the 10,000 photos, bundled in the app."
(cd "$root/arms/tauri/web" && bun install --frozen-lockfile && bun run build)
cd "$root/arms/tauri/ios"

# The first $photos photos of the manifest, with a manifest that names only them.
source_dir="${BASALT_LAB_HOME:-$HOME/BasaltLab}/dataset"
manifest="$source_dir/manifest.json"
# A named LAB_DATASET_DIR holds the images and their own manifest, as for make dataset-fetch.
[[ -z "${LAB_DATASET_DIR:-}" ]] || manifest="$LAB_DATASET_DIR/manifest.json"
rm -rf gen/dataset gen/apple
mkdir -p gen/dataset/images
jq --argjson n "$photos" '.images |= .[:$n] | .count = (.images | length) | .totalBytes = ([.images[].bytes] | add)' \
  "$manifest" >gen/dataset/manifest.json
jq -r '.images[].id' gen/dataset/manifest.json | while read -r id; do
  cp -c "${LAB_DATASET_DIR:-$source_dir/images}/$id.jpg" gen/dataset/images/
done

if [[ "$mode" == device ]]; then
  trap 'rm -f "${KEY_FILE:-}"' EXIT
  paid_signing_setup # TEAM_ID, SIGNING_ARGS, KEY_FILE
  APPLE_DEVELOPMENT_TEAM="$TEAM_ID"
  APPLE_API_KEY_PATH="$KEY_FILE"
  APPLE_API_KEY="$(apple_field ASC_KEY_ID asc-key-id)"
  APPLE_API_ISSUER="$(apple_field ASC_ISSUER_ID asc-issuer-id)"
  export APPLE_DEVELOPMENT_TEAM APPLE_API_KEY_PATH APPLE_API_KEY APPLE_API_ISSUER
fi

cargo tauri ios init --ci --skip-targets-install
cargo tauri icon ../icons/icon.png -o gen/icons >/dev/null

if [[ "$mode" == sim ]]; then
  cargo tauri ios build --ci --target aarch64-sim -- --locked
  exit 0
fi
cargo tauri ios build --ci --export-method debugging -- --locked
ipa="$(ls gen/apple/build/arm64/*.ipa)"
ready="${XDG_STATE_HOME:-$HOME/.local/state}/basalt-lab/iphone-ready"
mkdir -p "$ready"
cp "$ipa" "$ready/tauri-ios.ipa"
echo "tauri-ios: $ready/tauri-ios.ipa"
