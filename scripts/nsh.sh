#!/usr/bin/env bash
# nsh.sh <args..>: the pinned Native Shell CLI of arms/nsh/pin.toml, installed per user under BASALT_LAB_HOME (default
# ~/BasaltLab). Downloads the release of this host once, refuses another sha256, never touches ~/.nsh or PATH.
set -euo pipefail
repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
pin() { sed -n "s/^$1 = \"\(.*\)\"$/\1/p" "$repo/arms/nsh/pin.toml"; }
version="$(pin version)"
case "$(uname -sm)" in
  "Darwin arm64") host=macos-arm64 ;;
  "Linux x86_64") host=linux-x86_64 ;;
  "Linux aarch64" | "Linux arm64") host=linux-arm64 ;;
  *) echo "nsh: no pinned release for $(uname -sm)" >&2; exit 1 ;;
esac
sha="$(pin "sha256_${host//-/_}")"
base="${BASALT_LAB_HOME:-$HOME/BasaltLab}/nsh"
dir="$base/v$version"

if [[ ! -x "$dir/bin/nsh" ]]; then
  work="$(mktemp -d "${TMPDIR:-/tmp}/nsh.XXXXXX")"
  trap 'rm -rf "$work"' EXIT
  curl -fsSL -o "$work/nsh.tar.gz" "https://github.com/longbridge/nsh/releases/download/v$version/nsh-$host.tar.gz"
  if command -v sha256sum >/dev/null 2>&1; then got="$(sha256sum "$work/nsh.tar.gz")"; else got="$(shasum -a 256 "$work/nsh.tar.gz")"; fi
  got="${got%% *}"
  [[ "$got" == "$sha" ]] || { echo "nsh: the v$version archive has sha256 $got, pin.toml says $sha" >&2; exit 1; }
  mkdir -p "$dir"
  tar -xzf "$work/nsh.tar.gz" -C "$dir" --strip-components 1
fi

# The components nsh downloads and its caches (the type checker among them) stay beside the CLI.
export NSH_HOME="$base/home" NSH_CACHE="$base/cache"
export PATH="$HOME/.cargo/bin:$PATH"
# The cargo environment of the other bridge builds (core/ffi/build-env.sh). Without sccache every new worktree compiles
# nsh-base and nsh-testing again, about 3 and 1.7 GiB of rustc side by side; a cache hit costs next to nothing.
if [[ -z "${RUSTC_WRAPPER:-}" && "${LAB_SCCACHE:-1}" == 1 ]] && command -v sccache >/dev/null 2>&1; then
  export RUSTC_WRAPPER=sccache CARGO_INCREMENTAL=0
fi
if [[ -z "${CARGO_BUILD_JOBS:-}" ]]; then
  if command -v cargo-target-seed >/dev/null 2>&1; then CARGO_BUILD_JOBS="$(cargo-target-seed jobs)"; else CARGO_BUILD_JOBS=4; fi
  export CARGO_BUILD_JOBS
fi
# Checks and tests of the app, its twin and the module (mk/nsh.mk) share one target folder per worktree, so what they share
# is stored once. `package` keeps a target/ beside each app: the measured release builds and their clean_dirs are those,
# and in one folder the app and the twin would write the same binary.
if [[ "${1:-}" != package ]]; then
  export CARGO_TARGET_DIR="${CARGO_TARGET_DIR:-$repo/arms/nsh/target}"
fi
exec "$dir/bin/nsh" "$@"
