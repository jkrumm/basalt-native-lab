#!/usr/bin/env bash
# run.sh [item...]: builds and runs the Swift probes; each writes probes/swift/<item>/proof.*.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
build="$here/.build"
mkdir -p "$build"
# The fixtures are committed, so every stack reads the same bytes: swiftc fixtures/make.swift writes them anew.
fixtures="$here/../fixtures/files"
items=("$@")
[[ ${#items[@]} -gt 0 ]] || items=(shaders video wide-colour pdf-quicklook text share keychain windows menu-bar deep-links)
for item in "${items[@]}"; do
  echo "== $item"
  cp "$here/$item/probe.swift" "$build/main.swift"
  swiftc -swift-version 5 "$here/common.swift" "$build/main.swift" -o "$build/$item"
  if [[ "$item" == deep-links ]]; then
    "$here/../deep-link.sh" "$build/$item" basaltprobe-swift "$here/$item" "$fixtures"
    cat "$here/$item/proof.txt"
  else
    "$build/$item" "$here/$item" "$fixtures" || echo "$item: FAILED"
  fi
done
