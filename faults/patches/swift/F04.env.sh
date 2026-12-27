#!/usr/bin/env bash
# F04.env.sh <fresh lab home>: run the app afterwards with BASALT_LAB_HOME=<fresh lab home> (LAB_DB and LAB_DATASET_DIR unset),
# and without --lab-reset, which would replace the database. The real ~/BasaltLab/dataset is only read (APFS clone).
set -euo pipefail
home="${1:?usage: F04.env.sh <fresh lab home>}"
mkdir -p "$home"
home="$(cd "$home" && pwd -P)"
[[ "$home" != "$HOME/BasaltLab" ]] || { echo "F04: refusing the real lab home" >&2; exit 2; }
[[ -z "$(ls -A "$home")" ]] || { echo "F04: $home is not empty" >&2; exit 2; }
repo="${REPO:-$HOME/BasaltLab/faults/planter/swift}"
data="$home/arms/swift-mac"
mkdir -p "$data" "$home/dataset"
cp -cR "${LAB_SOURCE_IMAGES:-$HOME/BasaltLab/dataset/images}" "$home/dataset/images"
# The database the app would make on its first launch, made by the core's own command.
seed() {
  (cd "$repo/core" && PATH="$HOME/.cargo/bin:$PATH" factory slot run --name "fault swift" -- \
    cargo run --quiet --locked -p lab-cli -- seed --db "$1" --manifest "$repo/dataset/manifest.json")
}
seed "$data/lab.db"
rm -f "$data/lab.db-wal" "$data/lab.db-shm"
dd if=/dev/urandom of="$data/lab.db" bs=4096 count=1 conv=notrunc 2>/dev/null
echo "BASALT_LAB_HOME=$home"
