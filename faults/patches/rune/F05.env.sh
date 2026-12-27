#!/usr/bin/env bash
# Usage: F05.env.sh <fresh lab-home directory>
# Then launch the arm with BASALT_LAB_HOME=<that directory> (database: <home>/arms/rune-mac/lab.db) and no LAB_DATASET_DIR.
# Needs the core's `lab` binary: LAB_BIN, else core/target/debug/lab under the current directory
# (factory slot run --name "fault rune" -- cargo build --locked -p lab-cli, in core/).
set -euo pipefail
home="${1:?usage: F05.env.sh <fresh lab-home>}"
mkdir -p "$home"
home="$(cd "$home" && pwd)"
src="${LAB_DATASET_SOURCE:-$HOME/BasaltLab/dataset}"
[[ ! -e "$home/dataset" && ! -e "$home/arms/rune-mac/lab.db" ]] || { echo "$home is not fresh" >&2; exit 2; }
mkdir -p "$home/dataset" "$home/arms/rune-mac"
cp -c "$src/manifest.json" "$home/dataset/manifest.json"
cp -cR "$src/images" "$home/dataset/images"
python3 -I - "$home/dataset" <<'PY'
import json, os, sys
root = sys.argv[1]
ids = [i["id"] for i in json.load(open(os.path.join(root, "manifest.json")))["images"][:20]]
path = lambda n: os.path.join(root, "images", ids[n] + ".jpg")
for n in (1, 4, 9):
    os.remove(path(n))
os.truncate(path(12), 100)
PY
echo "BASALT_LAB_HOME=$home"
