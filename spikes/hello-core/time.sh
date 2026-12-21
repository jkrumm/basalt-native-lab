#!/usr/bin/env bash
# time.sh: a clean hello-core build of the three Apple targets, three ways: sccache off, sccache cold (empty cache), sccache
# warm (the cold run's cache, target dir wiped). Prints markdown rows (seconds). Run it inside the Apple slot (make toolchain-time).
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$here/../.." && pwd)"
# shellcheck source=../../scripts/lab-env.sh
source "$root/scripts/lab-env.sh"
work="$(mktemp -d "${TMPDIR:-/tmp}/hello-time.XXXXXX")"
trap 'sccache --stop-server >/dev/null 2>&1 || true; rm -rf "$work"' EXIT
export CARGO_INCREMENTAL=0 MACOSX_DEPLOYMENT_TARGET=14.0 IPHONEOS_DEPLOYMENT_TARGET=17.0
export CARGO_BUILD_JOBS="${CARGO_BUILD_JOBS:-4}"
export CARGO_TARGET_DIR="$work/target"
export SCCACHE_DIR="$work/sccache"

build() { # <label> <wrapper-or-empty>
  rm -rf "$CARGO_TARGET_DIR"
  local start end
  start=$(date +%s)
  for t in aarch64-apple-darwin aarch64-apple-ios aarch64-apple-ios-sim; do
    RUSTC_WRAPPER="$2" cargo build --locked --release --manifest-path "$here/Cargo.toml" --target "$t" >/dev/null 2>&1
  done
  end=$(date +%s)
  printf '| %s | %ss |\n' "$1" "$((end - start))"
}

echo "| clean hello-core build (3 targets, release) | wall time |"
echo "|-|-|"
# Fetch crates once so no row pays the download.
cargo fetch --locked --manifest-path "$here/Cargo.toml" >/dev/null 2>&1
build "sccache off" ""
sccache --stop-server >/dev/null 2>&1 || true
build "sccache on, empty cache" sccache
build "sccache on, warm cache" sccache
