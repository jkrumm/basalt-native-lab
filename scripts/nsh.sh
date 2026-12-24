#!/usr/bin/env bash
# nsh.sh <args..>: the pinned Native Shell CLI of arms/nsh/pin.toml, installed per user under BASALT_LAB_HOME (default
# ~/BasaltLab). Downloads the release once, refuses another sha256, never touches ~/.nsh or PATH.
set -euo pipefail
repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
pin() { sed -n "s/^$1 = \"\(.*\)\"$/\1/p" "$repo/arms/nsh/pin.toml"; }
version="$(pin version)"
sha="$(pin sha256_macos_arm64)"
base="${BASALT_LAB_HOME:-$HOME/BasaltLab}/nsh"
dir="$base/v$version"

if [[ ! -x "$dir/bin/nsh" ]]; then
  work="$(mktemp -d "${TMPDIR:-/tmp}/nsh.XXXXXX")"
  trap 'rm -rf "$work"' EXIT
  curl -fsSL -o "$work/nsh.tar.gz" "https://github.com/longbridge/nsh/releases/download/v$version/nsh-macos-arm64.tar.gz"
  got="$(shasum -a 256 "$work/nsh.tar.gz" | cut -d' ' -f1)"
  [[ "$got" == "$sha" ]] || { echo "nsh: the v$version archive has sha256 $got, pin.toml says $sha" >&2; exit 1; }
  mkdir -p "$dir"
  tar -xzf "$work/nsh.tar.gz" -C "$dir" --strip-components 1
fi

# The components nsh downloads and its build cache stay beside the CLI.
export NSH_HOME="$base/home"
export PATH="$HOME/.cargo/bin:$PATH"
exec "$dir/bin/nsh" "$@"
