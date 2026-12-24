#!/bin/sh
# Native Shell spike: the pin, rustup with the iOS target, xcodegen for the profile stub.
cd "$(dirname "$0")/../.." || exit 1
export PATH="$HOME/.cargo/bin:$PATH"
bad=0
need() { command -v "$1" >/dev/null 2>&1 || { echo "doctor nsh: missing $1 ($2)"; bad=1; }; }
need cargo "rustup"
need xcodegen "brew install xcodegen"
need jq "brew install jq"
need xcrun "Xcode"
grep -q '^version = "[0-9]' arms/nsh/pin.toml || { echo "doctor nsh: no version in arms/nsh/pin.toml"; bad=1; }
[ "$bad" = 0 ] && echo "doctor nsh: ok"
exit "$bad"
