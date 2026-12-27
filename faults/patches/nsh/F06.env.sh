#!/usr/bin/env bash
# Usage: NAME.env.sh <fresh lab home>. Leaves <home>/env.sh with the variables to launch with.
# The arm keeps its database at $BASALT_LAB_HOME/arms/nsh/lab.db (port.rs: paths), so a home of its own is a database of its own.
set -euo pipefail
home="${1:?usage: $0 <fresh lab home directory>}"
repo="${REPO:-$HOME/BasaltLab/faults/planter/nsh}"
source_dataset="${SOURCE_DATASET:-$HOME/BasaltLab/dataset}"
mkdir -p "$home"
home="$(cd "$home" && pwd)"
[[ -z "$(ls -A "$home")" ]] || { echo "$0: $home is not empty" >&2; exit 1; }
mkdir -p "$home/arms/nsh" "$home/dataset/images"
cp -c "$source_dataset/manifest.json" "$home/dataset/manifest.json"
cp -cR "$source_dataset/images/." "$home/dataset/images/"
printf 'export BASALT_LAB_HOME=%q\nexport LAB_DATASET_DIR=%q\n' "$home" "$home/dataset/images" >"$home/env.sh"
seed() {
  if [[ -x "${LAB_BIN:=$HOME/BasaltLab/faults/found/nsh-logs/bin/lab}" ]]; then
    "$LAB_BIN" seed --db "$home/arms/nsh/lab.db" --manifest "$home/dataset/manifest.json"
    return
  fi
  (cd "$repo/core" && CARGO_TARGET_DIR="$repo/arms/nsh/target" factory slot run --name "fault nsh" -- \
    cargo run --quiet --locked -p lab-cli -- seed --db "$home/arms/nsh/lab.db" --manifest "$home/dataset/manifest.json")
}
# The database sits on a volume of its own with no free block. Thumbnails stay outside it, so only the database is full.
# Undo with: hdiutil detach <home>/arms/nsh
mkdir -p "$home/thumbs"
hdiutil create -quiet -size 40m -fs HFS+ -layout NONE -volname labhome "$home/volume.dmg"
hdiutil attach -quiet -nobrowse -mountpoint "$home/arms/nsh" "$home/volume.dmg"
ln -s "$home/thumbs" "$home/arms/nsh/thumbs"
seed
# 32 KiB stay free: the -shm file a reader has to create. A write then finds no block for the -wal file.
head -c 32768 /dev/zero >"$home/arms/nsh/reserve"
for bs in 1m 4k 512; do dd if=/dev/zero of="$home/arms/nsh/fill-$bs" bs="$bs" 2>/dev/null || true; done
rm "$home/arms/nsh/reserve"
