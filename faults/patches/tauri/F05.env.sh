#!/usr/bin/env bash
# A lab home where photos 2 to 4 have no source image and photo 5 is cut to 100 bytes.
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
/usr/bin/python3 -I - "$home/dataset" <<'PY'
import json, os, sys
root = sys.argv[1]
ids = [i["id"] for i in json.load(open(os.path.join(root, "manifest.json")))["images"][1:5]]
for i in ids[:3]:
    os.remove(os.path.join(root, "images", i + ".jpg"))
os.truncate(os.path.join(root, "images", ids[3] + ".jpg"), 100)
print("missing:", *ids[:3], " truncated:", ids[3])
PY
echo "ready: BASALT_LAB_HOME=$home"
