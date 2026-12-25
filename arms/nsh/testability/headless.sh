#!/usr/bin/env bash
# headless.sh mac|phone prepare | tree|a11y|input: the nsh arm's testability commands (spec/arm-toml.md): `nsh test` without a
# window over app/headless.test.tsx, which prints one LAB line per verb. prepare builds the runner.
set -euo pipefail
usage() { echo "usage: headless.sh mac|phone prepare|tree|a11y|input" >&2; exit 2; }
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
shell="${1:-}" verb="${2:-}"
case "$shell" in mac | phone) ;; *) usage ;; esac
case "$verb" in prepare) only=tree ;; tree | a11y | input) only="$verb" ;; *) usage ;; esac
export LAB_DATASET_DIR="$root/dataset/images"
log="$(mktemp "${TMPDIR:-/tmp}/nsh-headless.XXXXXX")"
trap 'rm -f "$log"' EXIT
cd "$root/arms/nsh/app"
"$root/scripts/nsh.sh" test headless.test.tsx --filter "headless $shell $only" >"$log" 2>&1 || { cat "$log" >&2; exit 1; }
out="$(sed -n 's/^LAB //p' "$log")"
[[ -n "$out" ]] || { cat "$log" >&2; echo "headless.sh: the test printed nothing" >&2; exit 1; }
[[ "$verb" == prepare ]] || printf '%s\n' "$out"
