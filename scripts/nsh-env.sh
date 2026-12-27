# shellcheck shell=bash
# Sourced by nsh.sh and by `make nsh-crate` (mk/nsh.mk): one cargo environment for every dev build of the nsh arm, as the
# other bridge builds have it (core/ffi/build-env.sh). Without sccache every new worktree compiles nsh-base and nsh-testing
# again, about 3 and 1.7 GiB of rustc side by side; a cache hit costs next to nothing. LAB_SCCACHE=0 turns it off.
# POSIX sh: a make recipe sources this, and /bin/sh is dash in the Linux step image.
if [ -z "${RUSTC_WRAPPER:-}" ] && [ "${LAB_SCCACHE:-1}" = 1 ] && command -v sccache >/dev/null 2>&1; then
  export RUSTC_WRAPPER=sccache CARGO_INCREMENTAL=0
fi
if [ -z "${CARGO_BUILD_JOBS:-}" ]; then
  if command -v cargo-target-seed >/dev/null 2>&1; then CARGO_BUILD_JOBS="$(cargo-target-seed jobs)" || CARGO_BUILD_JOBS=4; else CARGO_BUILD_JOBS=4; fi
  export CARGO_BUILD_JOBS
fi
