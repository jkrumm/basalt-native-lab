#!/usr/bin/env bash
# Usage: F06.env.sh <fresh lab-home directory>
# Then launch the arm with BASALT_LAB_HOME=<that directory> (database: <home>/arms/rune-mac/lab.db) and no LAB_DATASET_DIR.
# Needs the core's `lab` binary: LAB_BIN, else core/target/debug/lab under the current directory
# (factory slot run --name "fault rune" -- cargo build --locked -p lab-cli, in core/).
set -euo pipefail
home="${1:?usage: F06.env.sh <fresh lab-home>}"
mkdir -p "$home"
home="$(cd "$home" && pwd)"
src="${LAB_DATASET_SOURCE:-$HOME/BasaltLab/dataset}"
[[ ! -e "$home/dataset" && ! -e "$home/arms/rune-mac/lab.db" ]] || { echo "$home is not fresh" >&2; exit 2; }
lab="${LAB_BIN:-$PWD/core/target/debug/lab}"
[[ -x "$lab" ]] || { echo "no lab binary at $lab" >&2; exit 2; }
mkdir -p "$home/dataset" "$home/arms/rune-mac"
cp -c "$src/manifest.json" "$home/dataset/manifest.json"
cp -cR "$src/images" "$home/dataset/images"
# The database directory is a small volume of its own, then filled to the last block. Undo with
# hdiutil detach "<home>/arms/rune-mac" before deleting <home>. Holds over repeated launches.
vol="$home/arms/rune-mac"
hdiutil create -quiet -size 12m -fs HFS+ -volname labdb "$home/db.dmg"
hdiutil attach -quiet -nobrowse -mountpoint "$vol" "$home/db.dmg"
db="$vol/lab.db"
"$lab" seed --db "$db" --manifest "$home/dataset/manifest.json" >/dev/null
# The WAL index must already exist: a full volume has no room to create it, and reads have to keep working.
sqlite3 "$db" '.filectrl persist_wal 1' 'PRAGMA wal_checkpoint(TRUNCATE);' >/dev/null
: >"$db-wal"
[[ -e "$db-shm" ]] || { echo "no $db-shm" >&2; exit 1; }
dd if=/dev/zero of="$vol/ballast" bs=65536 2>/dev/null || true
dd if=/dev/zero of="$vol/ballast2" bs=512 2>/dev/null || true
# SQLite deletes the WAL files at a clean close, and a full volume cannot take them back: keep them.
chmod a-w "$vol"
echo "BASALT_LAB_HOME=$home"
