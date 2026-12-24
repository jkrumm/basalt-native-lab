#!/usr/bin/env bash
# tauri-build.sh <cef|wry> [debug]: build the frontend, then the release (or debug) .app of one Tauri binary (arms/tauri/<runtime>).
# Run it in a slot (`scripts/apple-slot --build make tauri-build ARM=cef`). The app is signed ad hoc
# with the entitlements of its tauri.conf.json (CEF needs them: JIT, unsigned executable memory, library validation off);
# `make deploy` replaces the signature with Developer ID and keeps those entitlements (scripts/mac-sign.sh).
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$here/.." && pwd)"
# shellcheck source=lab-env.sh
source "$here/lab-env.sh"

runtime="${1:-}"
case "$runtime" in
  cef | wry) ;;
  *) echo "usage: tauri-build.sh <cef|wry> [debug]" >&2; exit 2 ;;
esac
profile=release flags=()
case "${2:-}" in
  "") ;;
  debug) profile=debug flags=(--debug) ;;
  *) echo "usage: tauri-build.sh <cef|wry> [debug]" >&2; exit 2 ;;
esac

(cd "$root/arms/tauri/web" && bun install --frozen-lockfile && bun run build)
cd "$root/arms/tauri/$runtime"
APPLE_SIGNING_IDENTITY=- cargo tauri build ${flags[@]+"${flags[@]}"} --bundles app -- --locked
app="$(ls -d target/$profile/bundle/macos/*.app | head -1)"
codesign --verify --strict "$app"
echo "tauri-build: $runtime $app"
