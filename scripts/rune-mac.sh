#!/usr/bin/env bash
# rune-mac.sh <lab-rune|lab-rune-hello>: the release build of that Mac binary and its ad-hoc signed bundle in
# arms/rune/target/bundle (the measured build carries no tooling feature). Compile and bundle run in apple-slot --build: the
# signature is ad hoc, so no identity and no Apple lock.
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
pkg="${1:?package}"
case "$pkg" in
  lab-rune) name="Basalt Lab Rune" id="com.jkrumm.basaltlab.rune.mac" ;;
  lab-rune-hello) name="Basalt Lab Hello Rune" id="com.jkrumm.basaltlab.rune.hello" ;;
  *) echo "rune-mac: unknown package $pkg" >&2; exit 2 ;;
esac
if [[ "${2:-}" != _bundle ]]; then
  "$root/scripts/rune-cargo.sh" build --release -p "$pkg"
  exec "$root/scripts/apple-slot" --build "$0" "$pkg" _bundle
fi
app="$root/arms/rune/target/bundle/$name.app"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS"
cp "$root/arms/rune/target/release/$pkg" "$app/Contents/MacOS/$pkg"
cat >"$app/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleExecutable</key><string>$pkg</string>
  <key>CFBundleIdentifier</key><string>$id</string>
  <key>CFBundleName</key><string>$name</string>
  <key>CFBundleDisplayName</key><string>$name</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>0.1.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
EOF
plutil -lint "$app/Contents/Info.plist" >/dev/null
if [[ "$pkg" == lab-rune ]]; then
  mkdir -p "$app/Contents/Resources"
  cp -R "$root/dataset/reader" "$app/Contents/Resources/reader"
fi
codesign --force --sign - "$app"
echo "rune-mac: $app"
