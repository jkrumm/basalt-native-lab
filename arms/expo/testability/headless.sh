#!/usr/bin/env bash
# headless.sh prepare | tree|a11y|input: the Expo arm's testability commands (spec/arm-toml.md), jest in Node with no
# simulator (headless.test.js). prepare installs the locked node_modules and warms jest's transform cache; a verb prints what
# the test wrote. The arm's screenshot is scripts/sim-shot.sh: no headless renderer draws React Native.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
verb="${1:-}"
tmp="$(mktemp -d "${TMPDIR:-/tmp}/lab-headless.XXXXXX")"
trap 'rm -rf "$tmp"' EXIT
run() { # <verb>
  (cd "$here/../lab" && LAB_VERB="$1" LAB_OUT="$tmp/out" ./node_modules/.bin/jest -c "$here/jest.config.js" --ci) >"$tmp/log" 2>&1 ||
    { cat "$tmp/log" >&2; exit 1; }
  [[ -s "$tmp/out" ]] || { cat "$tmp/log" >&2; echo "headless.sh: the test wrote nothing" >&2; exit 1; }
}
case "$verb" in
  prepare)
    [[ -x "$here/../lab/node_modules/.bin/jest" ]] || (cd "$here/../lab" && bun install --frozen-lockfile)
    run tree
    ;;
  tree | a11y | input) run "$verb"; cat "$tmp/out" ;;
  *) echo "usage: headless.sh prepare|tree|a11y|input" >&2; exit 2 ;;
esac
