#!/usr/bin/env bash
# Expo arm prerequisites of the dev host (nl-spike-expo). One line per finding; exit 1 if any is missing.
set -u
here="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
# shellcheck source=../lab-env.sh
source "$here/scripts/lab-env.sh"
rc=0
fail() { echo "expo: $*"; rc=1; }
for t in bun cmake ninja pod node; do
  command -v "$t" >/dev/null 2>&1 || fail "$t missing (brew install $([[ $t == pod ]] && echo cocoapods || echo "$t"))"
done
[[ "$rc" == 0 ]] && echo "expo: ok"
exit "$rc"
