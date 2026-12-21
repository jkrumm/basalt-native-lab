#!/usr/bin/env bash
# build.sh <version> <outdir>: compile the hello app, Developer ID sign it with the hardened runtime, zip it with ditto.
# Writes <outdir>/Basalt Lab Hello.app and <outdir>/hello-<version>.zip. Run it inside the Apple slot:
#   factory slot run --name basalt-native-lab-apple -- spikes/delivery/build.sh 0.0.1 build/delivery
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
version="${1:?usage: build.sh <version> <outdir>}"
out="${2:?usage: build.sh <version> <outdir>}"
# shellcheck source=lib.sh
source "$here/lib.sh"

app="$out/Basalt Lab Hello.app"
rm -rf "$app" "$out/hello-$version.zip"
mkdir -p "$app/Contents/MacOS"
swiftc -O -swift-version 5 -o "$app/Contents/MacOS/BasaltLabHello" "$here/hello/main.swift"
sed "s/@VERSION@/$version/g" "$here/hello/Info.plist.in" >"$app/Contents/Info.plist"

unlock_signing_keychain
resolve_developer_id
codesign --force --options runtime --timestamp --sign "$IDENTITY" "$app"
codesign --verify --deep --strict "$app"
flags="$(codesign -dv "$app" 2>&1)"
[[ "$flags" == *runtime* ]] || { echo "build: hardened runtime flag missing" >&2; exit 1; }
ditto -c -k --keepParent "$app" "$out/hello-$version.zip"
echo "built $out/hello-$version.zip"
