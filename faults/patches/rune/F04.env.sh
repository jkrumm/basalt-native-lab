#!/usr/bin/env bash
# Usage: F04.env.sh <fresh lab-home directory>
# Then launch the arm with BASALT_LAB_HOME=<that directory> (database: <home>/arms/rune-mac/lab.db) and no LAB_DATASET_DIR.
# Needs the core's `lab` binary: LAB_BIN, else core/target/debug/lab under the current directory
# (factory slot run --name "fault rune" -- cargo build --locked -p lab-cli, in core/).
set -euo pipefail
home="${1:?usage: F04.env.sh <fresh lab-home>}"
mkdir -p "$home"
home="$(cd "$home" && pwd)"
src="${LAB_DATASET_SOURCE:-$HOME/BasaltLab/dataset}"
[[ ! -e "$home/dataset" && ! -e "$home/arms/rune-mac/lab.db" ]] || { echo "$home is not fresh" >&2; exit 2; }
lab="${LAB_BIN:-$PWD/core/target/debug/lab}"
[[ -x "$lab" ]] || { echo "no lab binary at $lab" >&2; exit 2; }
mkdir -p "$home/dataset" "$home/arms/rune-mac"
cp -c "$src/manifest.json" "$home/dataset/manifest.json"
cp -cR "$src/images" "$home/dataset/images"
db="$home/arms/rune-mac/lab.db"
"$lab" seed --db "$db" --manifest "$home/dataset/manifest.json" >/dev/null
rm -f "$db-wal" "$db-shm"
dd if=/dev/urandom of="$db" bs=4096 count=1 conv=notrunc 2>/dev/null
echo "BASALT_LAB_HOME=$home"
