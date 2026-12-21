#!/usr/bin/env bash
# Build the session probe, wrap it as a signed bundle and as a bare executable, install both at a stable path.
# The path and the identifier-only requirement keep the Screen Recording and Accessibility grants across rebuilds
# (dotfiles docs/tcc.md "The launcher"). The build runs under the Apple slot.
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
dest=${SESSION_PROBE_HOME:-$HOME/.local/share/basalt-native-lab}
id=com.jkrumm.basaltlab.session-probe
pkg=$root/spikes/session

identity=$(security find-identity -v -p codesigning | awk -F'"' '/Apple Development/ {print $2; exit}')
[ -n "$identity" ] || { echo "session-build: no Apple Development identity in the keychain" >&2; exit 1; }

if [ -x "$root/scripts/apple-slot" ]; then
  slot=("$root/scripts/apple-slot")
else
  slot=(factory slot run --name basalt-native-lab-apple --)
fi

(cd "$pkg" && "${slot[@]}" swift build -c release)
bin=$pkg/.build/release/SessionProbe

app=$dest/SessionProbe.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$dest"
cp "$bin" "$app/Contents/MacOS/SessionProbe"
cp "$pkg/Info.plist" "$app/Contents/Info.plist"
cp "$bin" "$dest/session-probe"

req="designated => identifier \"$id\""
sign() { codesign --force --sign "$identity" --identifier "$id" -r="$req" --entitlements "$pkg/SessionProbe.entitlements" "$1"; }
sign "$app"
sign "$dest/session-probe"
codesign --verify --strict "$app"
codesign -dr - "$app" 2>&1 | grep -E 'designated|Identifier' || true
echo "session-build: installed $app and $dest/session-probe"
