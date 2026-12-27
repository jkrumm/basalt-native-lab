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
# Three of the first 20 photos lose their file, one more keeps 100 bytes.
ids=($(jq -r '.images[0:20][].id' "$home/dataset/manifest.json"))
for i in 2 5 9; do rm "$home/dataset/images/${ids[$i]}.jpg"; done
victim="$home/dataset/images/${ids[12]}.jpg"
head -c 100 "$victim" >"$victim.part" && mv "$victim.part" "$victim"
