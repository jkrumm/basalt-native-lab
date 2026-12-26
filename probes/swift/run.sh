#!/usr/bin/env bash
# run.sh [item...]: builds and runs the Swift probes; each writes probes/swift/<item>/proof.*.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
build="$here/.build"
mkdir -p "$build/fixtures"
if [[ ! -f "$build/fixtures/clip.mp4" ]]; then
  swiftc -O "$here/../fixtures/make.swift" -o "$build/make-fixtures"
  "$build/make-fixtures" "$build/fixtures"
fi
items=("$@")
[[ ${#items[@]} -gt 0 ]] || items=(shaders video wide-colour pdf-quicklook text share keychain windows menu-bar deep-links)
for item in "${items[@]}"; do
  echo "== $item"
  cp "$here/$item/probe.swift" "$build/main.swift"
  swiftc -swift-version 5 "$here/common.swift" "$build/main.swift" -o "$build/$item"
  if [[ "$item" == deep-links ]]; then
    "$here/../deep-link.sh" "$build/$item" basaltprobe-swift "$here/$item" "$build/fixtures"
    cat "$here/$item/proof.txt"
  else
    "$build/$item" "$here/$item" "$build/fixtures" || echo "$item: FAILED"
  fi
done
