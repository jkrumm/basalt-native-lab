#!/usr/bin/env bash
# rune-cargo.sh <cargo args...>: cargo in arms/rune through scripts/apple-slot --build: a factory slot and not the Apple one, so
# a compile never holds the host-wide lock other repos wait on. Normal priority: background priority pins a build to the
# efficiency cores, 8 to 20 times as long on this host.
# With sccache installed the build uses it (LAB_SCCACHE=0 turns it off; the clean-build KPI runs with it off).
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/../arms/rune"
export PATH="$HOME/.cargo/bin:$PATH"
# nextest reads -j as test threads: cap its compile through cargo's own variable.
export CARGO_BUILD_JOBS="${RUNE_JOBS:-4}"
if [[ "${LAB_SCCACHE:-1}" != 0 ]] && command -v sccache >/dev/null 2>&1; then
  export RUSTC_WRAPPER=sccache CARGO_INCREMENTAL=0
fi
cmd=(cargo "$@" --locked -j "${RUNE_JOBS:-4}")
# nextest and clippy take the flags before the "--" of the tool below them
if [[ " $* " == *" -- "* ]]; then
  head=() tail=() seen=0
  for a in "$@"; do
    [[ "$a" == -- ]] && seen=1
    if (( seen )); then tail+=("$a"); else head+=("$a"); fi
  done
  cmd=(cargo "${head[@]}" --locked -j "${RUNE_JOBS:-4}" "${tail[@]}")
fi
exec ../../scripts/apple-slot --build "${cmd[@]}"
