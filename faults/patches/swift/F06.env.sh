#!/usr/bin/env bash
# F06.env.sh <fresh lab home>: run the app afterwards with BASALT_LAB_HOME=<fresh lab home> (LAB_DB and LAB_DATASET_DIR unset),
# and without --lab-reset, which would replace the database. The real ~/BasaltLab/dataset is only read (APFS clone).
set -euo pipefail
home="${1:?usage: F06.env.sh <fresh lab home>}"
mkdir -p "$home"
home="$(cd "$home" && pwd -P)"
[[ "$home" != "$HOME/BasaltLab" ]] || { echo "F06: refusing the real lab home" >&2; exit 2; }
[[ -z "$(ls -A "$home")" ]] || { echo "F06: $home is not empty" >&2; exit 2; }
repo="${REPO:-$HOME/BasaltLab/faults/planter/swift}"
data="$home/arms/swift-mac"
mkdir -p "$data" "$home/dataset"
cp -cR "${LAB_SOURCE_IMAGES:-$HOME/BasaltLab/dataset/images}" "$home/dataset/images"
# The database the app would make on its first launch, made by the core's own command.
seed() {
  (cd "$repo/core" && PATH="$HOME/.cargo/bin:$PATH" factory slot run --name "fault swift" -- \
    cargo run --quiet --locked -p lab-cli -- seed --db "$1" --manifest "$repo/dataset/manifest.json")
}
# The database sits on a volume of its own with no free block: reads work, every write is SQLite's "database or disk is
# full". Undo with: hdiutil detach "<home>/volume"
seed "$home/seeded.db"
hdiutil create -quiet -size 40m -fs HFS+ -volname labdata "$home/volume.dmg"
mkdir "$home/volume"
hdiutil attach -quiet -nobrowse -mountpoint "$home/volume" "$home/volume.dmg"
cat "$home/seeded.db" >"$home/volume/lab.db"
rm "$home/seeded.db"
# Room for SQLite's shared-memory index alone, which opening a WAL database needs even to read.
dd if=/dev/zero of="$home/volume/index-room" bs=32768 count=1 2>/dev/null
ln -s "$home/volume/lab.db" "$data/lab.db"
dd if=/dev/zero of="$home/volume/other.bin" bs=1048576 2>/dev/null || true
dd if=/dev/zero of="$home/volume/other2.bin" bs=4096 2>/dev/null || true
rm "$home/volume/index-room"
echo "BASALT_LAB_HOME=$home"
