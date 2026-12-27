#!/usr/bin/env bash
# A lab home whose database has its first 4 KiB overwritten.
# Launch the arm with BASALT_LAB_HOME=<fresh lab home> and LAB_DB, LAB_DATASET_DIR, LAB_MANIFEST unset.
# The arm's database is <lab home>/arms/tauri-wry/lab.db (LAB_DB points it elsewhere).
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
seed "$home/arms/tauri-wry/lab.db"
rm -f "$home/arms/tauri-wry/lab.db-wal" "$home/arms/tauri-wry/lab.db-shm"
dd if=/dev/urandom of="$home/arms/tauri-wry/lab.db" bs=4096 count=1 conv=notrunc 2>/dev/null
echo "ready: BASALT_LAB_HOME=$home"
