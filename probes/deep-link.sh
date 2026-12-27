#!/usr/bin/env bash
# deep-link.sh <binary> <scheme> [args...]: wraps the binary in a throwaway bundle that claims <scheme>, opens
# <scheme>://probe/42 through LaunchServices, and unregisters the bundle again. The binary writes its own proof.
set -euo pipefail
bin="$1" scheme="$2"
shift 2
# LaunchServices does not register a bundle under the temporary folder, so it sits beside the binary.
work="$(mktemp -d "$(dirname "$bin")/bundle.XXXXXX")"
app="$work/Probe.app"
lsregister=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
opened=""
cleanup() {
  # The bundle's app gives up by itself after a while; wait for it, or it writes its proof over a later run's.
  if [[ -n "$opened" ]]; then wait "$opened" || true; fi
  "$lsregister" -u "$app" || echo "deep-link: could not unregister $app" >&2
  rm -rf "$work"
}
trap cleanup EXIT
mkdir -p "$app/Contents/MacOS"
cp "$bin" "$app/Contents/MacOS/probe"
cat >"$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleExecutable</key><string>probe</string>
  <key>CFBundleIdentifier</key><string>dev.basaltlab.probe.$scheme</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>LSUIElement</key><true/>
  <key>CFBundleURLTypes</key><array><dict>
    <key>CFBundleURLName</key><string>probe</string>
    <key>CFBundleURLSchemes</key><array><string>$scheme</string></array>
  </dict></array>
</dict></plist>
PLIST
codesign --force --sign - "$app"
"$lsregister" -f "$app"
open -g -n -W "$app" --args "$@" &
opened=$!
sleep 2
open -g "$scheme://probe/42"
wait "$opened"
opened=""
