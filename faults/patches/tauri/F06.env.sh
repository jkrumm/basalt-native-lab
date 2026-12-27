#!/usr/bin/env bash
# A lab home whose database sits on a full volume: reads work, every write fails.
# Launch the arm with BASALT_LAB_HOME=<fresh lab home> and LAB_DB, LAB_DATASET_DIR, LAB_MANIFEST unset.
# The arm's database is <lab home>/arms/tauri-wry/lab.db (LAB_DB points it elsewhere).
# The volume stays mounted at <lab home>/vol: detach it afterwards with `hdiutil detach <lab home>/vol`.
set -euo pipefail
home="${1:?usage: $0 <fresh lab home>}"
mkdir -p "$home"
home="$(cd "$home" && pwd)"
data="${LAB_SOURCE_DATASET:-$HOME/BasaltLab/dataset}"
repo="${LAB_REPO:-$HOME/BasaltLab/faults/planter/tauri}"
mkdir -p "$home/dataset" "$home/arms/tauri-wry"
[ -e "$home/dataset/images" ] || cp -c -R "$data/images" "$home/dataset/images"
cp -c "$data/manifest.json" "$home/dataset/manifest.json"
seed() {
  (cd "$repo/core" && PATH="$HOME/.cargo/bin:$PATH" factory slot run --again --name "fault tauri" -- \
    cargo run --quiet --locked -p lab-cli -- seed --db "$1" --manifest "$home/dataset/manifest.json")
}
vol="$home/vol"
mkdir -p "$vol"
hdiutil create -quiet -size 24m -fs HFS+ -volname basaltlab "$home/vol.dmg"
hdiutil attach -quiet -nobrowse -mountpoint "$vol" "$home/vol.dmg"
seed "$home/seed.db"
cp "$home/seed.db" "$vol/lab.db"
rm -f "$home/seed.db" "$home/seed.db-wal" "$home/seed.db-shm"
ln -s "$vol/lab.db" "$home/arms/tauri-wry/lab.db"
# 32 KiB are held back for SQLite's shared-memory index, so the database still opens and reads.
dd if=/dev/zero of="$vol/reserve" bs=1k count=32 2>/dev/null
dd if=/dev/zero of="$vol/pad" bs=1m 2>/dev/null || true
dd if=/dev/zero of="$vol/pad2" bs=4k 2>/dev/null || true
dd if=/dev/zero of="$vol/pad3" bs=512 2>/dev/null || true
rm "$vol/reserve"
echo "ready: BASALT_LAB_HOME=$home (detach later: hdiutil detach $vol)"
