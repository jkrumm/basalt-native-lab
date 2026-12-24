#!/usr/bin/env bash
# build-xcframework.sh: lab-ffi as an XCFramework and its Swift bindings. Run it through scripts/apple-slot --build (make ffi-xcframework).
#   cargo static libs for macOS, iOS and the iOS simulator -> the crate's own uniffi-bindgen -> xcodebuild -create-xcframework
# Writes core/ffi/build/LabCore.xcframework and core/ffi/swift/Sources/LabCore/LabCore.swift, both untracked, and names the
# content they were built from in core/ffi/build/.content (scripts/changed.sh --key ffi), which `make ffi-xcframework` reads.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=build-env.sh
source "$here/build-env.sh"

out="$here/build"
# FFI_TARGETS (space separated) builds fewer slices: a measured arm build compiles its own platform only (kpi-build).
read -ra targets <<<"${FFI_TARGETS:-aarch64-apple-darwin aarch64-apple-ios aarch64-apple-ios-sim}"
content() { (cd "$here/../.." && scripts/changed.sh --key ffi 2>/dev/null) || true; }
key="$(content)"
rm -f "$out/.content"
cd "$here/.."
for t in "${targets[@]}"; do
  cargo build --locked --release -p lab-ffi --lib --target "$t"
done

gen="$out/bindings"
rm -rf "$gen" "$out/LabCore.xcframework"
mkdir -p "$gen/headers"
# The generator is this crate's own bin, never the installed uniffi-bindgen: it always matches the uniffi the crate links.
cargo run --locked --quiet -p lab-ffi --features cli --bin uniffi-bindgen -- \
  generate --library "$CARGO_TARGET_DIR/${targets[0]}/release/liblab_ffi.a" --language swift --out-dir "$gen"
mv "$gen/LabCoreFFI.h" "$gen/headers/"
mv "$gen/LabCoreFFI.modulemap" "$gen/headers/module.modulemap"

args=()
for t in "${targets[@]}"; do args+=(-library "$CARGO_TARGET_DIR/$t/release/liblab_ffi.a" -headers "$gen/headers"); done
xcodebuild -create-xcframework "${args[@]}" -output "$out/LabCore.xcframework" >/dev/null
mkdir -p "$here/swift/Sources/LabCore"
mv "$gen/LabCore.swift" "$here/swift/Sources/LabCore/LabCore.swift"
rm -rf "$gen"
# not for a build whose sources changed under it
if [[ -n "$key" && "$key" == "$(content)" ]]; then echo "$key${FFI_TARGETS:+ $FFI_TARGETS}" >"$out/.content"; fi
echo "ffi-xcframework: $out/LabCore.xcframework"
