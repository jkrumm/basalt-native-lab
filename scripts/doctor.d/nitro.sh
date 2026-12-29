#!/usr/bin/env bash
# NitroUI arm prerequisites of the dev host. One line per finding; exit 1 if any is missing.
set -u
here="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
# shellcheck source=../lab-env.sh
source "$here/scripts/lab-env.sh"
rc=0
fail() { echo "nitro: $*"; rc=1; }
for t in bun xcodegen; do
  command -v "$t" >/dev/null 2>&1 || fail "$t missing (brew install $t)"
done
[[ "$rc" == 0 ]] && echo "nitro: ok"
exit "$rc"
