#!/usr/bin/env bash
# Builds labdrive and the sampler and installs the driver as a signed bundle at one stable path:
#   $BASALT_LAB_HOME/bin/labdrive.app   (default ~/BasaltLab) with StallWindow inside
#   $BASALT_LAB_HOME/bin/labdrive       the command: runs the bundle's executable
# The path and the identifier-only requirement keep the Accessibility and Screen Recording grants across rebuilds
# (docs/spikes/session.md). Run it inside the Apple slot: make labdrive.
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=lab-env.sh
source "$root/scripts/lab-env.sh"
pkg="$root/harness/labdrive"
bin="${BASALT_LAB_HOME:-$HOME/BasaltLab}/bin"
app="$bin/labdrive.app"
id=com.jkrumm.basaltlab.labdrive

identity="$(security find-identity -v -p codesigning | awk -F'"' '/Apple Development/ {print $2; exit}')"
[[ -n "$identity" ]] || { echo "labdrive-build: no Apple Development identity in the keychain" >&2; exit 1; }

swift build -c release --package-path "$pkg"
"$root/scripts/a11y-fixture.sh"
cargo build --release --locked --manifest-path "$root/harness/sampler/Cargo.toml"

# Signed beside the old bundle, then swapped in: a failed build or signature leaves the working driver alone.
mkdir -p "$bin"
stage="$(mktemp -d "$bin/.labdrive.XXXXXX")"
trap 'rm -rf "$stage"' EXIT
new="$stage/labdrive.app"
mkdir -p "$new/Contents/MacOS" "$new/Contents/Resources"
# Inside the bundle before it is signed; scripts/labdrive-stamp.sh compares it with the tree a run comes from.
"$root/scripts/labdrive-stamp.sh" write "$new/Contents/Resources/lab-build"
cp "$pkg/.build/release/labdrive" "$pkg/.build/release/StallWindow" "$new/Contents/MacOS/"
cp "$pkg/Info.plist" "$new/Contents/Info.plist"
codesign --force --sign "$identity" --identifier "$id.stall-window" "$new/Contents/MacOS/StallWindow"
codesign --force --sign "$identity" --identifier "$id" -r="designated => identifier \"$id\"" "$new"
codesign --verify --strict --deep "$new"
rm -rf "$app"
mv "$new" "$app"

cp "$root/scripts/labdrive-shim.sh" "$stage/labdrive"
chmod +x "$stage/labdrive"
mv -f "$stage/labdrive" "$bin/labdrive"
echo "labdrive-build: installed $app ($(head -1 "$app/Contents/Resources/lab-build"))"
"$bin/labdrive" grants || true
