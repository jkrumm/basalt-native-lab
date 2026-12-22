#!/usr/bin/env bash
# rating-set.sh <campaign>   make rating-set: the blind rating set from results/<campaign>/frames/{mac,phone}, the key in
#                            results/<campaign>/rating/rating-key.json (never pushed), rating-<campaign>.zip to the MacBook.
#                            SEED=n repeats a set; NOPUSH=1 stops after the zip; FORCE=1 replaces an existing key.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$here/.." && pwd)"
# shellcheck source=lab-env.sh
source "$here/lab-env.sh"

campaign="${1:-}"
case "$campaign" in
  "" | [.-]* | *[!A-Za-z0-9._-]*) echo "rating-set: CAMPAIGN=<tag> is required" >&2; exit 2 ;;
esac
dir="$root/results/$campaign"
if [[ -e "$dir/rating/rating-key.json" && "${FORCE:-}" != 1 ]]; then
  echo "rating-set: $dir/rating/rating-key.json exists; ratings of that set need it. FORCE=1 replaces it" >&2
  exit 1
fi
tmp="$(mktemp -d "${TMPDIR:-/tmp}/lab-rating.XXXXXX")"
trap 'rm -rf "$tmp"' EXIT
bun "$root/harness/owner/rating-set.ts" "$dir" "$tmp/set" "$campaign" ${SEED:+"$SEED"}
ditto -c -k "$tmp/set" "$tmp/rating-$campaign.zip"
if [[ "${NOPUSH:-}" == 1 ]]; then
  cp "$tmp/rating-$campaign.zip" "$dir/rating/"
  echo "rating-set: $dir/rating/rating-$campaign.zip (not pushed)"
else
  "$here/mac-deploy.sh" put "$tmp/rating-$campaign.zip"
fi
