#!/usr/bin/env bash
# kpi-loc.sh [arm id] [--campaign C] [--spec FILE] [--root DIR]: code lines of spec/loc.toml (PROTOCOL.md section 2).
# With an arm (or one section in the spec) it prints the number, the screens on stderr; else one line per section.
# --campaign records the arm's loc run. --spec without --root counts from the spec's own directory.
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=lab-env.sh
source "$root/scripts/lab-env.sh"
# shellcheck source=kpi-lib.sh
source "$root/scripts/kpi-lib.sh"

arm="" campaign="" spec="" from=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --campaign) campaign="$2"; shift 2 ;;
    --spec) spec="$2"; shift 2 ;;
    --root) from="$2"; shift 2 ;;
    -*) echo "usage: kpi-loc.sh [arm] [--campaign C] [--spec FILE] [--root DIR]" >&2; exit 2 ;;
    *) arm="$1"; shift ;;
  esac
done
if [[ -z "$spec" ]]; then spec="$root/spec/loc.toml"; from="${from:-$root}"; fi
from="${from:-$(dirname "$spec")}"
[[ -z "$campaign" || -n "$arm" ]] || { echo "kpi-loc: --campaign records one arm: name it" >&2; exit 2; }
command -v tokei >/dev/null 2>&1 || { echo "kpi-loc: tokei is missing (make doctor)" >&2; exit 3; }

lines="$(python3 -I "$root/scripts/kpi-loc.py" ${arm:+"$arm"} --spec "$spec" --root "$from")"
printf '%s\n' "$lines"
if [[ -n "$campaign" ]]; then
  if [[ "$lines" == 0 ]]; then kpi_mark "$campaign" "$arm" loc "no file matches the arm's globs"; else
    kpi_record "$campaign" "$arm" loc lines "$lines" "[$lines]"
  fi
fi
