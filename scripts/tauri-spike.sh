#!/bin/sh
# Tauri hello twins (nl-spike-tauri): build both release bundles, sign the CEF one, probe the image, print the result lines.
# Usage: scripts/tauri-spike.sh [cef|wry]...   (default both). Builds run inside the Apple slot via mk/tauri.mk.
# Output: one "<arm> <key>=<value>" line per metric, the format docs/spikes/tauri.md carries.
set -eu
cd "$(dirname "$0")/.."
root=$(pwd)
hello=arms/tauri/hello
export PATH="$HOME/.cargo/bin:/opt/homebrew/bin:$PATH"
runtimes=${*:-cef wry}

identity=$(security find-identity -v -p codesigning | sed -n 's/.*"\(Developer ID Application: [^"]*\)".*/\1/p' | head -1)
[ -n "$identity" ] || { echo "no Developer ID Application identity" >&2; exit 1; }

(cd $hello/frontend && bun install --frozen-lockfile && bun run build)

for rt in $runtimes; do
  dir=$hello/$rt
  [ "${KEEP:-0}" = 1 ] || rm -rf "$dir/target"
  start=$(date +%s)
  if [ "$rt" = cef ]; then
    (cd "$dir" && APPLE_SIGNING_IDENTITY="$identity" cargo tauri build --bundles app -- --locked)
  else
    (cd "$dir" && cargo tauri build --bundles app -- --locked)
  fi
  clean=$(( $(date +%s) - start ))
  app=$(ls -d "$dir"/target/release/bundle/macos/*.app | head -1)
  kib=$(du -sk "$app" | cut -f1)
  zip="$dir/target/release/bundle/$rt.zip"
  ditto -c -k --keepParent "$app" "$zip"
  zkib=$(du -sk "$zip" | cut -f1)
  # one warm-up (fresh profile), then five runs; the median of the five is image_ms
  bin=$(ls "$app"/Contents/MacOS/* | head -1)
  SPIKE_EXIT=1 "$bin" >/dev/null 2>&1 || true
  : > "$dir/target/probe.txt"
  for _ in 1 2 3 4 5; do
    SPIKE_EXIT=1 "$bin" 2>/dev/null | sed -n 's/^image ok ms=\([0-9.]*\) url=\([^ ]*\).*/\1 \2/p' | head -1 >> "$dir/target/probe.txt" || true
  done
  ok_runs=$(wc -l < "$dir/target/probe.txt" | tr -d ' ')
  if [ "$ok_runs" = 5 ]; then ms=$(cut -d' ' -f1 "$dir/target/probe.txt" | sort -n | sed -n 3p); else ms=""; echo "$rt: only $ok_runs of 5 probe runs printed image ok" >&2; fi
  transport=$(cut -d' ' -f2 "$dir/target/probe.txt" | sed -n 1p)
  if [ "$rt" = cef ]; then
    codesign --verify --deep --strict "$app" && echo "cef codesign_verify=ok" >&2
    codesign -dvv "$app" 2>&1 | grep '^Authority=' >&2 || true
  fi
  mib() { awk -v k="$1" 'BEGIN { printf "%.1f", k / 1024 }'; }
  echo "$rt size_mib=$(mib "$kib")"
  echo "$rt zip_mib=$(mib "$zkib")"
  echo "$rt clean_build_s=$clean"
  echo "$rt image_ms=${ms:-fail}"
  echo "$rt transport=${transport:-fail}"
done
