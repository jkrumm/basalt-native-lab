#!/usr/bin/env bash
# rune-cargo.sh <cargo args...>: cargo in arms/rune at background priority, in a factory test slot (not the Apple lock:
# a compile never holds the host-wide lock other repos wait on). Inside an Apple slot it is already in a slot.
# With sccache installed the build uses it (LAB_SCCACHE=0 turns it off; the clean-build KPI runs with it off).
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/../arms/rune"
export PATH="$HOME/.cargo/bin:$PATH"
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
command -v taskpolicy >/dev/null 2>&1 && cmd=(taskpolicy -b "${cmd[@]}")
if [[ -z "${LAB_APPLE_SLOT:-}${CI:-}" ]] && command -v factory >/dev/null 2>&1; then
  exec factory slot run --name "basalt-native-lab-rune" -- "${cmd[@]}"
fi
exec "${cmd[@]}"
