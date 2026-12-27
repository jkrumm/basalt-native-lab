#!/usr/bin/env bash
# F05.env.sh <fresh-lab-home>: prints the environment the Expo arm reads for a lab home prepared here. Launch with those
# variables set (xcrun simctl launch forwards SIMCTL_CHILD_*). The database is <home>/arms/expo-ios/lab.db, the pictures
# <home>/dataset/images (an APFS clone). Nothing outside <home> is written. Do not pass --lab-reset.
set -euo pipefail
home="${1:?usage: F05.env.sh <fresh-lab-home>}"
mkdir -p "$home/arms/expo-ios" "$home/dataset"
home="$(cd "$home" && pwd)"
repo="${REPO:-$HOME/SourceRoot/basalt-native-lab}"
src="${SOURCE_IMAGES:-$HOME/BasaltLab/dataset/images}"
[[ -d "$home/dataset/images" ]] || cp -c -R "$src" "$home/dataset/images"
# Display positions 1, 5 and 6 (0-based) lose their file, position 9 is cut to 100 bytes.
ids=($(python3 -I -c 'import json,sys; [print(i["id"]) for i in json.load(open(sys.argv[1]))["images"][:12]]' "$repo/dataset/manifest.json"))
for i in 1 5 6; do rm -f "$home/dataset/images/${ids[$i]}.jpg"; done
cut="$home/dataset/images/${ids[9]}.jpg"
head -c 100 "$src/${ids[9]}.jpg" > "$cut.tmp" && mv -f "$cut.tmp" "$cut"
echo "removed: ${ids[1]} ${ids[5]} ${ids[6]}  truncated: ${ids[9]}" >&2
echo "export SIMCTL_CHILD_BASALT_LAB_HOME='$home'"
echo "export SIMCTL_CHILD_LAB_DATASET_DIR='$home/dataset/images'"
