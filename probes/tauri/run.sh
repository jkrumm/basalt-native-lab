#!/usr/bin/env bash
# run.sh <wry|cef> [item...]: builds the probe app of one runtime as a debug .app and runs each item.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
runtime="${1:?usage: run.sh <wry|cef> [item...]}"
shift
build="$here/.build"
fixtures="$here/../fixtures/files"
export PATH="$HOME/.cargo/bin:$PATH" CARGO_BUILD_JOBS="${CARGO_BUILD_JOBS:-4}"

(cd "$here/web" && bun install --frozen-lockfile)
mkdir -p "$build/web"
cp "$here"/web/*.html "$here"/web/node_modules/pdfjs-dist/legacy/build/pdf{,.worker}.min.mjs "$fixtures"/* "$build/web/"
for item in shaders video wide-colour pdf-quicklook text; do cp "$here/$item/probe.js" "$build/web/$item.js"; done

(cd "$here/$runtime" && APPLE_SIGNING_IDENTITY=- cargo tauri build --debug --bundles app -- --locked)
app="$here/$runtime/target/debug/bundle/macos/Basalt Probe $runtime.app"
exe="$app/Contents/MacOS/probe-tauri-$runtime"
lsregister=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister

items=("$@")
[[ ${#items[@]} -gt 0 ]] || items=(shaders video wide-colour pdf-quicklook text share keychain windows menu-bar deep-links)
for item in "${items[@]}"; do
  echo "== $runtime $item"
  mkdir -p "$here/$item"
  if [[ "$item" == deep-links ]]; then
    "$lsregister" -f "$app"
    open -g -n -W "$app" --args "$item" "$here" "$fixtures" &
    opened=$!
    sleep 4
    open -g "basaltprobe-$runtime://probe/42"
    wait "$opened"
    "$lsregister" -u "$app" || echo "run.sh: could not unregister $app" >&2
    cat "$here/$item/proof-$runtime.txt"
  else
    "$exe" "$item" "$here" "$fixtures" || echo "$runtime $item: FAILED"
  fi
done
