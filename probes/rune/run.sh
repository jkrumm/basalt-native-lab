#!/usr/bin/env bash
# run.sh [item...]: builds the Rune probe binary (debug, which carries the headless CLI) and runs each item.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
export PATH="$HOME/.cargo/bin:$PATH" CARGO_BUILD_JOBS="${CARGO_BUILD_JOBS:-4}"
(cd "$here" && cargo build --locked)
bin="$here/target/debug/probe-rune"
export PROBE_DIR="$here" PROBE_FIXTURES="$here/../fixtures/files"

items=("$@")
[[ ${#items[@]} -gt 0 ]] || items=(shaders video wide-colour pdf-quicklook text share keychain windows menu-bar deep-links)
for item in "${items[@]}"; do
  echo "== $item"
  mkdir -p "$here/$item"
  rm -f "$here/$item/proof.txt"
  case "$item" in
    shaders | wide-colour | pdf-quicklook | text)
      PROBE_ITEM="$item" "$bin" --snap "$here/$item/proof.png" || echo "$item: FAILED" ;;
    video)
      PROBE_ITEM="$item" "$bin" --snap "$here/$item/proof.png" --at 0.6 || echo "$item: FAILED" ;;
    deep-links)
      # open(1) passes no environment on, so the bundle gets a wrapper that sets it.
      wrapper="$here/target/debug/deep-link-wrapper"
      printf '#!/bin/sh\nPROBE_ITEM=deep-links PROBE_DIR=%q PROBE_FIXTURES=%q exec %q\n' "$PROBE_DIR" "$PROBE_FIXTURES" "$bin" >"$wrapper"
      chmod +x "$wrapper"
      "$here/../deep-link.sh" "$wrapper" basaltprobe-rune || echo "$item: FAILED" ;;
    *)
      PROBE_ITEM="$item" "$bin" || echo "$item: FAILED" ;;
  esac
  if [[ -f "$here/$item/proof.txt" ]]; then cat "$here/$item/proof.txt"; else echo "(no text output)"; fi
done
