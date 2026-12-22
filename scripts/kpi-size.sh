#!/usr/bin/env bash
# kpi-size.sh <arm id> [--campaign C] | --app PATH: the release .app on disk (du -k) and zipped, in MiB, frameworks included
# (PROTOCOL.md section 2). The value is the size on disk; the samples are [disk, zipped].
# Exit: 0 ok, 2 usage, 3 not run (not built, or an iPhone arm: its thinned size needs the arm's archive).
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=lab-env.sh
source "$root/scripts/lab-env.sh"
# shellcheck source=kpi-lib.sh
source "$root/scripts/kpi-lib.sh"

arm="" campaign="" app=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --campaign) campaign="$2"; shift 2 ;;
    --app) app="$2"; shift 2 ;;
    -*) echo "usage: kpi-size.sh <arm> [--campaign C] | --app PATH" >&2; exit 2 ;;
    *) arm="$1"; shift ;;
  esac
done
[[ -n "$arm$app" && ( -z "$campaign" || -n "$arm" ) ]] || { echo "usage: kpi-size.sh <arm> [--campaign C] | --app PATH" >&2; exit 2; }

skip() { echo "kpi-size: not run: $1" >&2; kpi_mark "$campaign" "$arm" bundle-size "$1"; exit 3; }
if [[ -z "$app" ]]; then
  [[ "$("$root/scripts/arms.sh" field "$arm" platform)" == macos ]] || skip "iPhone thinning size report is not built"
  app="$("$root/scripts/arms.sh" app "$arm")"
fi
[[ -d "$app" ]] || skip "$(basename "$app") is not built"

tmp="$(mktemp -d "${TMPDIR:-/tmp}/kpi-size.XXXXXX")"
trap 'rm -rf "$tmp"' EXIT
kib="$(du -sk "$app" | cut -f1)"
ditto -c -k --keepParent "$app" "$tmp/app.zip"
bytes="$(stat -f %z "$tmp/app.zip")"
read -r disk zipped < <(awk -v k="$kib" -v b="$bytes" 'BEGIN { printf "%.2f %.2f\n", k / 1024, b / 1048576 }')
echo "bundle-size disk=$disk MiB zipped=$zipped MiB"
[[ -z "$campaign" ]] || kpi_record "$campaign" "$arm" bundle-size MiB "$disk" "[$disk,$zipped]"
