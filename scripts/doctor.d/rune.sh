#!/bin/sh
# Rune arm toolchain: the pinned Rust toolchain with the iOS target, xcodegen for the profile stub, devicectl.
# Prints one line per missing piece and exits 1 when any is missing.
cd "$(dirname "$0")/../.." || exit 1
export PATH="$HOME/.cargo/bin:$PATH"
bad=0
need() { command -v "$1" >/dev/null 2>&1 || { echo "doctor rune: missing $1 ($2)"; bad=1; }; }
need rustup "https://rustup.rs"
need cargo "rustup"
need xcodegen "brew install xcodegen"
need jq "brew install jq"
need rg "brew install ripgrep"
need xcrun "Xcode"
if command -v rustup >/dev/null 2>&1; then
  chan="$(sed -nE 's/^channel = "(.*)"/\1/p' arms/rune/rust-toolchain.toml)"
  rustup toolchain list | grep -q "^$chan-" || { echo "doctor rune: toolchain $chan missing (cd arms/rune && rustup show)"; bad=1; }
  for t in aarch64-apple-ios aarch64-apple-ios-sim; do
    rustup +"$chan" target list --installed 2>/dev/null | grep -qx "$t" || { echo "doctor rune: target $t missing for $chan"; bad=1; }
  done
fi
[ "$bad" = 0 ] && echo "doctor rune: ok"
exit "$bad"
