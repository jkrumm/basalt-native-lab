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

# FULL_RATE=1 (wry only): the second app of arms/tauri/wry, WebKit at the display's own rate. Not an arm, never deployed.
label=CEF
[[ "$runtime" == cef ]] || label=Wry
name="Basalt Lab Tauri $label"
if [[ "${FULL_RATE:-}" == 1 ]]; then
  [[ "$runtime" == wry && "${LAB_HELLO:-}" != 1 ]] || { echo "tauri-build: FULL_RATE=1 is the wry app, without LAB_HELLO" >&2; exit 2; }
  flags+=(--features full-rate --config tauri.full-rate.conf.json)
  name="Basalt Lab Tauri Wry 120"
fi

# LAB_HELLO=1: the floor twin, the same shell with empty screens, under its own name and bundle id (arm-hello.toml).
if [[ "${LAB_HELLO:-}" == 1 ]]; then
  export LAB_HELLO VITE_LAB_HELLO=1
  name="Basalt Lab Hello Tauri $label"
  flags+=(--config "{\"productName\":\"Basalt Lab Hello Tauri $label\",\"identifier\":\"com.jkrumm.basaltlab.tauri-$runtime.hello\"}")
else
  unset LAB_HELLO VITE_LAB_HELLO
fi

# A cargo job per core is what takes a release build past the step's memory budget; kpi-build names its own count.
export CARGO_BUILD_JOBS="${CARGO_BUILD_JOBS:-4}"

(cd "$root/arms/tauri/web" && bun install --frozen-lockfile && bun run build)
cd "$root/arms/tauri/$runtime"
APPLE_SIGNING_IDENTITY=- cargo tauri build ${flags[@]+"${flags[@]}"} --bundles app -- --locked
app="target/$profile/bundle/macos/$name.app"
codesign --verify --strict "$app"
echo "tauri-build: $runtime $app"
