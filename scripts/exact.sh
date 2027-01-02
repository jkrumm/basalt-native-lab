#!/usr/bin/env bash
# exact.sh <args..>: the `exact` CLI of the commit in arms/exact/pin.toml. The first call clones Exact into
# BASALT_LAB_HOME/exact/<commit> (default ~/BasaltLab) and builds the CLI into that folder: nothing on PATH, nothing in
# ~/.cargo/bin. Exact builds apps from that checkout's sources, so a checkout on another commit is refused.
set -euo pipefail
repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=lab-env.sh
source "$repo/scripts/lab-env.sh"
pin() { sed -n "s/^$1 = \"\(.*\)\"$/\1/p" "$repo/arms/exact/pin.toml"; }
commit="$(pin commit)"
rust="$(pin rust)"
[[ -n "$commit" && -n "$rust" ]] || { echo "exact: arms/exact/pin.toml names no commit or rust" >&2; exit 1; }
base="${BASALT_LAB_HOME:-$HOME/BasaltLab}/exact"
dir="$base/$commit"

if [[ ! -d "$dir/.git" ]]; then
  git init -q "$dir"
  git -C "$dir" remote add origin https://github.com/expo/exact.git
  git -C "$dir" fetch -q --depth 1 origin "$commit"
  git -C "$dir" checkout -q --detach FETCH_HEAD
fi
head="$(git -C "$dir" rev-parse HEAD)"
[[ "$head" == "$commit" ]] || { echo "exact: $dir is on $head, pin.toml says $commit" >&2; exit 1; }

# Rustup takes this over every rust-toolchain.toml, the app's repo included: Exact is built with its own Rust.
export RUSTUP_TOOLCHAIN="$rust"
export EXACT_NATIVE_CACHE="$base/cache"
cli="$dir/target/lab/bin/exact"
# The checkout's own iOS linker, for `apple-tool`. On CI it is built with the CLI, so one cache holds both.
tool="$dir/target/lab/bin/exact-apple-tool"
install() { # <crate folder of the checkout>
  CARGO_TARGET_DIR="$dir/target/lab-build" cargo install --locked --path "$1" --root "$dir/target/lab" >&2
}
# On CI also beside a restored CLI: the runner's rustup holds none of it.
if [[ ! -x "$cli" || -n "${CI:-}" ]]; then
  rustup toolchain install "$rust" --profile minimal --component rustfmt,clippy,rust-src \
    --target wasm32-unknown-unknown,aarch64-apple-ios,aarch64-apple-ios-sim >&2
fi
if [[ ! -x "$cli" ]]; then
  (cd "$dir" && bun install --frozen-lockfile >&2 && install cli)
fi
if [[ ! -x "$tool" && (-n "${CI:-}" || "${1:-}" == apple-tool) ]]; then
  (cd "$dir" && install apple/tool)
fi
# Exact builds apps with --offline, and beside a restored CLI the runner's cargo holds none of the crates.
if [[ -n "${CI:-}" ]]; then (cd "$dir" && cargo fetch --locked >&2); fi
# The arm's one module lives in arms/exact/modules/lab. Exact takes a provider in Rust only from a real folder of the app
# (no link), so an app that lists local/lab gets a copy of what Exact reads of it, which git ignores. An app with a Swift
# provider of its own under that name (the hello twin) keeps it.
if [[ -f app.json ]] && grep -q '"local/lab"' app.json && [[ ! -d modules/lab/apple ]]; then
  mkdir -p modules/lab/rust
  rsync -rc "$repo/arms/exact/modules/lab/module.contract" modules/lab/
  rsync -rc --delete "$repo/arms/exact/modules/lab/rust/" modules/lab/rust/
fi
[[ "${1:-}" == apple-tool ]] || exec "$cli" "$@"
# exact.sh apple-tool <args..>: that linker. It reads paths from the checkout's root.
shift
cd "$dir"
exec "$tool" "$@"
