#!/usr/bin/env bash
# build-rn.sh: the React Native package in core/ffi/rn from the same crate. Run it through scripts/apple-slot --build (make ffi-rn).
#   bun install (the pinned uniffi-bindgen-react-native) -> ubrn: iOS static libs, XCFramework, TypeScript and C++ bindings,
#   the turbo module and its podspec
# Everything it writes under rn/ is untracked; package.json, bun.lock and ubrn.config.yaml are the package's sources.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=build-env.sh
source "$here/build-env.sh"

cd "$here/rn"
bun install --frozen-lockfile
rm -rf cpp ios src LabCore.podspec LabCoreFramework.xcframework
# FFI_TARGETS as in build-xcframework.sh: a measured arm build compiles its own platform only (kpi-build).
only=()
[[ -z "${FFI_TARGETS:-}" ]] || only=(--targets "${FFI_TARGETS// /,}")
./node_modules/.bin/ubrn build ios --config ubrn.config.yaml --and-generate --release ${only[@]+"${only[@]}"}
[[ -s src/generated/lab_ffi.ts ]] || { echo "ffi-rn: ubrn wrote no src/generated/lab_ffi.ts" >&2; exit 1; }
echo "ffi-rn: $here/rn"
