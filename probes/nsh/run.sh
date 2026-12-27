#!/usr/bin/env bash
# run.sh sim|mac: `sim` drives the views in the iPhone simulator (screenshots and shown text); `mac` packages the Mac
# app and runs each system item in it. Run under scripts/apple-slot.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/../.." && pwd)"
nsh="$root/scripts/nsh.sh"
mode="${1:?usage: run.sh sim|mac [item...]}"
shift
cd "$here/app"
mkdir -p .build
if [[ "$mode" == sim ]]; then
  "$nsh" test probe.test.tsx --target ios 2>&1 | tee .build/sim.log
  for item in shaders video wide-colour pdf-quicklook text share keychain; do
    { grep -E "PROOFTEXT $item |PROOF " .build/sim.log | grep -E "PROOFTEXT $item " || echo "no result line in the run"; } >"$item/proof-sim.txt"
  done
  exit 0
fi
"$nsh" package --target macos --id dev.basaltlab.probe.nsh --sign - -o "$here/app/.build/mac"
app="$(find "$here/app/.build/mac" -maxdepth 1 -name '*.app' | head -n 1)"
lsregister=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
out="${TMPDIR%/}/basalt-probe-nsh.txt"
items=("$@")
[[ ${#items[@]} -gt 0 ]] || items=(keychain pdf-quicklook windows menu-bar share deep-links)
"$lsregister" -f "$app"
for item in "${items[@]}"; do
  echo "== mac $item"
  rm -f "$out"
  mkdir -p "$item"
  open -g -n "$app" --args "$item"
  sleep 5
  if [[ "$item" == deep-links ]]; then
    open -g "basaltprobe-nsh://probe/42"
    sleep 4
  fi
  pkill -f "$app/Contents/MacOS" || echo "run.sh: $item had already exited"
  if [[ "$item" == pdf-quicklook && -f "${TMPDIR%/}/basalt-probe-nsh-pdf.png" ]]; then
    mv "${TMPDIR%/}/basalt-probe-nsh-pdf.png" "$item/proof-mac.png"
  fi
  if [[ -f "$out" ]]; then cp "$out" "$item/proof-mac.txt"; else echo "no result within the run" >"$item/proof-mac.txt"; fi
  cat "$item/proof-mac.txt"
done
"$lsregister" -u "$app" || echo "run.sh: could not unregister $app" >&2
