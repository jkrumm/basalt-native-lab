# shellcheck shell=bash
# Sourced by the two bridge builds (build-xcframework.sh, build-rn.sh): one cargo environment, so they share the iOS libraries.
# shellcheck source=../../scripts/lab-env.sh
source "$(dirname "${BASH_SOURCE[0]}")/../../scripts/lab-env.sh"
CARGO_TARGET_DIR="${CARGO_TARGET_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/target}"
export CARGO_TARGET_DIR
# At or below every arm's deployment target: the linker warns when a library is newer than its app.
export MACOSX_DEPLOYMENT_TARGET=14.0 IPHONEOS_DEPLOYMENT_TARGET=16.4
export CARGO_INCREMENTAL=0
# sccache only when installed; never in .cargo/config.toml (docs/spikes/toolchain.md).
if [[ -z "${RUSTC_WRAPPER:-}" && "${LAB_SCCACHE:-1}" == 1 ]] && command -v sccache >/dev/null 2>&1; then export RUSTC_WRAPPER=sccache; fi
if [[ -z "${CARGO_BUILD_JOBS:-}" ]]; then
  if command -v cargo-target-seed >/dev/null 2>&1; then CARGO_BUILD_JOBS="$(cargo-target-seed jobs)"; else CARGO_BUILD_JOBS=4; fi
  export CARGO_BUILD_JOBS
fi
