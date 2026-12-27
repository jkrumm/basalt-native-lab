#!/usr/bin/env bash
# F06.env.sh <fresh-lab-home>: prints the environment the Expo arm reads for a lab home prepared here. Launch with those
# variables set (xcrun simctl launch forwards SIMCTL_CHILD_*). The database is <home>/arms/expo-ios/lab.db, the pictures
# <home>/dataset/images (an APFS clone). Nothing outside <home> is written. Do not pass --lab-reset.
set -euo pipefail
home="${1:?usage: F06.env.sh <fresh-lab-home>}"
mkdir -p "$home/arms/expo-ios" "$home/dataset"
home="$(cd "$home" && pwd)"
repo="${REPO:-$HOME/SourceRoot/basalt-native-lab}"
src="${SOURCE_IMAGES:-$HOME/BasaltLab/dataset/images}"
[[ -d "$home/dataset/images" ]] || cp -c -R "$src" "$home/dataset/images"
# The database lives alone on a small volume that is then filled. Detach it afterwards:
#   hdiutil detach <home>/vol
lab="${LAB_BIN:-$repo/core/target/release/lab}"
[[ -x "$lab" ]] || { echo "no lab binary at $lab: build core/lab-cli (release) or set LAB_BIN" >&2; exit 1; }
hdiutil create -quiet -size 40m -fs HFS+ -volname labvol -type UDIF "$home/vol.dmg"
mkdir -p "$home/vol"
hdiutil attach -quiet -nobrowse -mountpoint "$home/vol" "$home/vol.dmg"
"$lab" seed --db "$home/vol/lab.db" --manifest "$repo/dataset/manifest.json" >&2
ln -sfn "$home/vol/lab.db" "$home/arms/expo-ios/lab.db"
# The shared-memory and log files exist before the volume fills, so the database still opens and reads.
dd if=/dev/zero of="$home/vol/lab.db-shm" bs=32768 count=1 2>/dev/null
: > "$home/vol/lab.db-wal"
dd if=/dev/zero of="$home/vol/fill" bs=65536 2>/dev/null || true
dd if=/dev/zero of="$home/vol/fill2" bs=512 2>/dev/null || true
echo "export SIMCTL_CHILD_BASALT_LAB_HOME='$home'"
echo "export SIMCTL_CHILD_LAB_DATASET_DIR='$home/dataset/images'"
