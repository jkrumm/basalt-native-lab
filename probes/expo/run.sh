#!/usr/bin/env bash
# run.sh [item...]: builds the Expo probe for the booted simulator, then launches it once per item. A proof is the lines the
# app wrote (app/<item>/proof.txt) and a simulator screenshot (app/<item>/proof.png).
# Run it inside the Apple slot with a simulator: scripts/apple-slot --sim probes/expo/run.sh
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
app="$here/app"
out="$app/.build"
id=dev.basaltlab.probe.expo
items=("$@")
[[ ${#items[@]} -gt 0 ]] || items=(shaders video wide-colour pdf-quicklook text share keychain deep-links)

cd "$app"
bun install --frozen-lockfile
CI=1 ./node_modules/.bin/expo prebuild --platform ios --clean
udid="$(xcrun simctl list devices booted -j | jq -r '[.devices[][]][0].udid // empty')"
if [[ -z "$udid" ]]; then
  udid="$(xcrun simctl list devices available -j | jq -r '[.devices[][] | select(.name == "iPhone 17")][0].udid // empty')"
  [[ -n "$udid" ]] || { echo "no iPhone 17 simulator" >&2; exit 1; }
  xcrun simctl boot "$udid"
  xcrun simctl bootstatus "$udid"
fi
xcodebuild -quiet -workspace ios/BasaltProbeExpo.xcworkspace -scheme BasaltProbeExpo -configuration Release \
  -derivedDataPath "$out/dd" -destination "id=$udid" build
xcrun simctl install "$udid" "$out/dd/Build/Products/Release-iphonesimulator/BasaltProbeExpo.app"
trap 'xcrun simctl uninstall "$udid" "$id"' EXIT
for item in "${items[@]}"; do
  proof="$app/$item/proof.txt"
  rm -f "$proof"
  SIMCTL_CHILD_PROBE_ITEM="$item" SIMCTL_CHILD_PROBE_OUT="$proof" SIMCTL_CHILD_PROBE_FIXTURES="$here/../fixtures/files" \
    xcrun simctl launch --terminate-running-process "$udid" "$id"
  sleep 7
  [[ "$item" != wide-colour ]] || sleep 5
  xcrun simctl io "$udid" screenshot "$app/$item/proof.png"
  echo "== $item"
  if [[ -f "$proof" ]]; then cat "$proof"; else echo "no proof file"; fi
done
