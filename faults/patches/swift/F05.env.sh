#!/usr/bin/env bash
# F05.env.sh <fresh lab home>: run the app afterwards with BASALT_LAB_HOME=<fresh lab home> (LAB_DB and LAB_DATASET_DIR unset),
# and without --lab-reset, which would replace the database. The real ~/BasaltLab/dataset is only read (APFS clone).
set -euo pipefail
home="${1:?usage: F05.env.sh <fresh lab home>}"
mkdir -p "$home"
home="$(cd "$home" && pwd -P)"
[[ "$home" != "$HOME/BasaltLab" ]] || { echo "F05: refusing the real lab home" >&2; exit 2; }
[[ -z "$(ls -A "$home")" ]] || { echo "F05: $home is not empty" >&2; exit 2; }
repo="${REPO:-$HOME/BasaltLab/faults/planter/swift}"
data="$home/arms/swift-mac"
mkdir -p "$data" "$home/dataset"
cp -cR "${LAB_SOURCE_IMAGES:-$HOME/BasaltLab/dataset/images}" "$home/dataset/images"
# The grid shows the manifest's order: photos 2 to 5 are on the first screen.
ids=()
while IFS= read -r id; do ids+=("$id"); done < <(python3 -I -c 'import json,sys
print("\n".join(i["id"] for i in json.load(open(sys.argv[1]))["images"][1:5]))' "$repo/dataset/manifest.json")
for n in 0 1 2; do rm "$home/dataset/images/${ids[$n]}.jpg"; done
cut="$home/dataset/images/${ids[3]}.jpg"
head -c 100 "$cut" >"$cut.cut"
mv "$cut.cut" "$cut"
echo "BASALT_LAB_HOME=$home"
echo "removed: ${ids[0]} ${ids[1]} ${ids[2]}; truncated to 100 bytes: ${ids[3]}"
