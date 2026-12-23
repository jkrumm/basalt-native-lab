#!/usr/bin/env bash
# changed.sh <part> -- <command...>: the lead tier's path gate, for compiles and for the slow script tests. Runs the command when the branch or the working tree changes
# a file the part reads, against the merge base with origin/master; else it says so in one line and exits 0. CI set,
# LAB_ALL set (`make check`), no origin/master or a git error run everything.
set -euo pipefail

part="${1:?usage: changed.sh <part> -- command...}"
shift 2
set -f # the list below holds patterns, never expanded against the tree

# The one list of what each part reads. A new path dependency, include_str!, build.rs
# input or file a test reads goes here. A path ending in / is a directory, a * matches any run of characters. This script
# counts for every part, the toolchain pin for every Rust one.
all="rust-toolchain.toml .cargo/ scripts/changed.sh"
rust="$all scripts/lab-env.sh"
case "$part" in
  core) # include_str! of themes.json (core/theme); tests read dataset/
    reads="$rust core/ tokens/out/themes.json dataset/ mk/core.mk mk/ci.mk" ;;
  harness) # tests hash dataset/manifest.json
    reads="$rust harness/sampler/ dataset/manifest.json mk/harness.mk" ;;
  hello)
    reads="$rust spikes/hello-core/ mk/toolchain.mk" ;;
  web) # tests read dataset/reader
    reads="scripts/changed.sh arms/tauri/ tokens/ dataset/reader/ mk/tauri.mk" ;;
  delivery) # scripts/deliver.test.sh reads the arm files
    reads="scripts/ arms/*/arm*.toml mk/deliver.mk" ;;
  runner) # harness/ios-runner/Scripts/runner.test.sh
    reads="scripts/ harness/ios-runner/ spec/scenarios/ mk/harness.mk" ;;
  gate) # scripts/changed.test.sh
    reads="scripts/changed.sh scripts/changed.test.sh scripts/lab-env.sh Makefile mk/" ;;
  lock) # scripts/apple-slot.test.sh
    reads="$all scripts/apple-slot scripts/apple-slot.test.sh scripts/lab-env.sh mk/toolchain.mk" ;;
  *)
    echo "changed.sh: unknown part '$part'" >&2
    exit 2 ;;
esac

run() { exec "$@"; }

[[ -z "${CI:-}" && -z "${LAB_ALL:-}" ]] || run "$@"
base="$(git merge-base origin/master HEAD 2>/dev/null)" || run "$@"
# --no-renames: a file moved out of a part still counts for it.
changed="$(git -c core.quotePath=false diff --name-only --no-renames "$base" &&
  git -c core.quotePath=false ls-files --others --exclude-standard)" || run "$@"

while IFS= read -r file; do
  for path in $reads; do
    [[ "$path" != */ ]] || path="$path*"
    # shellcheck disable=SC2053 # a pattern on purpose
    if [[ "$file" == $path ]]; then run "$@"; fi
  done
done <<<"$changed"

echo "$part: skipped, no change since origin/master in $reads"
