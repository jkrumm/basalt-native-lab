#!/usr/bin/env bash
# Builds the a11y walker's fixture app at harness/labdrive/Fixtures/A11yFixture.app (untracked). Run it in the Apple slot.
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
pkg="$root/harness/labdrive"
app="$pkg/Fixtures/A11yFixture.app"

swift build -c release --package-path "$pkg" --product A11yFixture
rm -rf "$app"
mkdir -p "$app/Contents/MacOS"
cp "$pkg/.build/release/A11yFixture" "$app/Contents/MacOS/"
cat >"$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleExecutable</key><string>A11yFixture</string>
  <key>CFBundleIdentifier</key><string>com.jkrumm.basaltlab.a11y-fixture</string>
  <key>CFBundlePackageType</key><string>APPL</string>
</dict></plist>
PLIST
codesign --force --sign - "$app"
echo "a11y-fixture: built $app"
