#!/usr/bin/env bash
# F04.env.sh <fresh-lab-home>: prints the environment the Expo arm reads for a lab home prepared here. Launch with those
# variables set (xcrun simctl launch forwards SIMCTL_CHILD_*). The database is <home>/arms/expo-ios/lab.db, the pictures
# <home>/dataset/images (an APFS clone). Nothing outside <home> is written. Do not pass --lab-reset.
set -euo pipefail
home="${1:?usage: F04.env.sh <fresh-lab-home>}"
mkdir -p "$home/arms/expo-ios" "$home/dataset"
home="$(cd "$home" && pwd)"
repo="${REPO:-$HOME/SourceRoot/basalt-native-lab}"
src="${SOURCE_IMAGES:-$HOME/BasaltLab/dataset/images}"
[[ -d "$home/dataset/images" ]] || cp -c -R "$src" "$home/dataset/images"
lab="${LAB_BIN:-$repo/core/target/release/lab}"
[[ -x "$lab" ]] || { echo "no lab binary at $lab: build core/lab-cli (release) or set LAB_BIN" >&2; exit 1; }
"$lab" seed --db "$home/arms/expo-ios/lab.db" --manifest "$repo/dataset/manifest.json" >&2
rm -f "$home/arms/expo-ios/lab.db-wal" "$home/arms/expo-ios/lab.db-shm"
dd if=/dev/urandom of="$home/arms/expo-ios/lab.db" bs=4096 count=1 conv=notrunc 2>/dev/null
echo "export SIMCTL_CHILD_BASALT_LAB_HOME='$home'"
echo "export SIMCTL_CHILD_LAB_DATASET_DIR='$home/dataset/images'"
