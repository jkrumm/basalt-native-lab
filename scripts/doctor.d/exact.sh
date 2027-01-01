#!/bin/sh
# Expo Exact spike: the pin, rustup for its own toolchain, Bun for its install, Xcode.
cd "$(dirname "$0")/../.." || exit 1
export PATH="$HOME/.cargo/bin:$PATH"
bad=0
need() { command -v "$1" >/dev/null 2>&1 || { echo "doctor exact: missing $1 ($2)"; bad=1; }; }
need rustup "rustup"
need bun "brew install oven-sh/bun/bun"
need jq "brew install jq"
need xcrun "Xcode"
grep -q '^commit = "[0-9a-f]\{40\}"$' arms/exact/pin.toml || { echo "doctor exact: no commit in arms/exact/pin.toml"; bad=1; }
[ "$bad" = 0 ] && echo "doctor exact: ok"
exit "$bad"
