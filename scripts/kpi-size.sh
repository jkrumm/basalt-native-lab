#!/usr/bin/env bash
# kpi-size.sh <arm id> [--campaign C] | --app PATH: the release .app's size in MiB (PROTOCOL.md section 2). A Mac arm: on disk
# (du -k) and zipped, frameworks included. An iPhone arm: the App Thinning size report for iPhone15,4, uncompressed and
# compressed, of the built device app (signed or not) wrapped in an archive and exported with a development signature,
# which needs the team's key and the Apple slot. The value is the first number; the samples are both.
# Exit: 0 ok, 1 the export failed, 2 usage, 3 not run (not built).
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=lab-env.sh
source "$root/scripts/lab-env.sh"
# shellcheck source=kpi-lib.sh
source "$root/scripts/kpi-lib.sh"

arm="" campaign="" app=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --campaign) campaign="$2"; shift 2 ;;
    --app) app="$2"; shift 2 ;;
    -*) echo "usage: kpi-size.sh <arm> [--campaign C] | --app PATH" >&2; exit 2 ;;
    *) arm="$1"; shift ;;
  esac
done
[[ -n "$arm$app" && ( -z "$campaign" || -n "$arm" ) ]] || { echo "usage: kpi-size.sh <arm> [--campaign C] | --app PATH" >&2; exit 2; }

skip() { echo "kpi-size: not run: $1" >&2; kpi_mark "$campaign" "$arm" bundle-size "$1"; exit 3; }
platform=macos
if [[ -z "$app" ]]; then
  platform="$("$root/scripts/arms.sh" field "$arm" platform)"
  app="$("$root/scripts/arms.sh" app "$arm")"
fi
[[ -d "$app" ]] || skip "$(basename "$app") is not built"
[[ "$platform" == macos || -n "${LAB_APPLE_SLOT:-}" ]] ||
  exec "$root/scripts/apple-slot" "$0" "$arm" ${campaign:+--campaign "$campaign"}

tmp="$(mktemp -d "${TMPDIR:-/tmp}/kpi-size.XXXXXX")"
trap 'rm -rf "$tmp"' EXIT
if [[ "$platform" == ios ]]; then
  # shellcheck source=lab-device.sh
  source "$root/scripts/lab-device.sh"
  trap 'rm -rf "$tmp"; rm -f "${KEY_FILE:-}"' EXIT
  paid_signing_setup
  name="$(basename "$app")"
  plist() { /usr/libexec/PlistBuddy -c "$1" "$tmp/a.xcarchive/Info.plist" >/dev/null; }
  mkdir -p "$tmp/a.xcarchive/Products/Applications"
  ditto "$app" "$tmp/a.xcarchive/Products/Applications/$name"
  # Xcode thins only an app that names its platform, which a bundle made outside Xcode (Rune) does not: the copy does.
  info="$tmp/a.xcarchive/Products/Applications/$name/Info.plist"
  if ! /usr/libexec/PlistBuddy -c "Print :CFBundleSupportedPlatforms" "$info" >/dev/null 2>&1; then
    /usr/libexec/PlistBuddy -c "Add :CFBundleSupportedPlatforms array" -c "Add :CFBundleSupportedPlatforms:0 string iPhoneOS" \
      -c "Add :DTPlatformName string iphoneos" "$info"
  fi
  plist "Add :ArchiveVersion integer 2"
  plist "Add :Name string ${name%.app}"
  plist "Add :SchemeName string ${name%.app}"
  plist "Add :CreationDate date $(LC_ALL=C date)"
  plist "Add :ApplicationProperties dict"
  plist "Add :ApplicationProperties:ApplicationPath string Applications/$name"
  plist "Add :ApplicationProperties:CFBundleIdentifier string $("$root/scripts/arms.sh" bundle "$arm")"
  plist "Add :ApplicationProperties:Team string $TEAM_ID"
  cat >"$tmp/export.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>method</key><string>debugging</string>
  <key>signingStyle</key><string>automatic</string>
  <key>teamID</key><string>$TEAM_ID</string>
  <key>thinning</key><string>iPhone15,4</string>
</dict></plist>
PLIST
  xcodebuild -exportArchive -archivePath "$tmp/a.xcarchive" -exportPath "$tmp/out" -exportOptionsPlist "$tmp/export.plist" \
    "${SIGNING_ARGS[@]}" >"$tmp/export.log" 2>&1 || { tail -n 40 "$tmp/export.log" >&2; echo "kpi-size: the export failed" >&2; exit 1; }
  read -r disk zipped <<<"$(python3 -I "$root/scripts/kpi-thinning.py" "$tmp/out/App Thinning Size Report.txt")"
  [[ -n "$zipped" ]] || exit 1
  echo "bundle-size thinned=$disk MiB compressed=$zipped MiB"
  [[ -z "$campaign" ]] || kpi_record "$campaign" "$arm" bundle-size MiB "$disk" "[$disk,$zipped]"
  exit 0
fi
kib="$(du -sk "$app" | cut -f1)"
ditto -c -k --keepParent "$app" "$tmp/app.zip"
bytes="$(stat -f %z "$tmp/app.zip")"
read -r disk zipped < <(awk -v k="$kib" -v b="$bytes" 'BEGIN { printf "%.2f %.2f\n", k / 1024, b / 1048576 }')
echo "bundle-size disk=$disk MiB zipped=$zipped MiB"
[[ -z "$campaign" ]] || kpi_record "$campaign" "$arm" bundle-size MiB "$disk" "[$disk,$zipped]"
