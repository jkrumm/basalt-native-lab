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
seed
rm -f "$home/arms/nsh/lab.db-wal" "$home/arms/nsh/lab.db-shm"
printf 'lab\n%.0s' {1..1024} | dd of="$home/arms/nsh/lab.db" bs=4096 count=1 conv=notrunc 2>/dev/null
