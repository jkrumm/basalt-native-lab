#!/bin/sh
# Toolchain for the Tauri arm (nl-spike-tauri): cargo-tauri 3 alpha, cmake and ninja (the CEF build), bun, a Developer ID identity.
fail=0
PATH="$HOME/.cargo/bin:/opt/homebrew/bin:$PATH"
need() { command -v "$1" >/dev/null 2>&1 || { echo "tauri: missing $1 ($2)"; fail=1; }; }
need cargo "rustup"
need cmake "brew install cmake"
need ninja "brew install ninja"
need bun "brew install bun"
if command -v cargo >/dev/null 2>&1; then
  cargo tauri --version 2>/dev/null | grep -q '^tauri-cli 3.0.0-alpha.7$' \
    || { echo "tauri: cargo-tauri 3.0.0-alpha.7 not installed (cargo install tauri-cli --version 3.0.0-alpha.7 --locked)"; fail=1; }
fi
security find-identity -v -p codesigning | grep -q 'Developer ID Application' \
  || { echo "tauri: no Developer ID Application identity in the keychain"; fail=1; }
[ $fail = 0 ] && echo "tauri: ok"
exit $fail
