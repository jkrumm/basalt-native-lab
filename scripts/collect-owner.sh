#!/usr/bin/env bash
# collect-owner.sh <campaign>   make collect-owner: fetch the owner lane's results and the pages' JSON files from the
# MacBook into a fresh temp dir, merge them into results/<campaign>/{owner,env,frames/mac,rating} and pack. DRY=1 prints
# the commands. Running it again replaces what the last run brought.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$here/.." && pwd)"
# shellcheck source=lab-env.sh
source "$here/lab-env.sh"

campaign="${1:-}"
case "$campaign" in
  "" | [.-]* | *[!A-Za-z0-9._-]*) echo "collect-owner: CAMPAIGN=<tag> is required" >&2; exit 2 ;;
esac
dir="$root/results/$campaign"
remote="BasaltLab/results/$campaign/owner"
kinds="ratings voiceover notes"

if [[ "${DRY:-}" == 1 ]]; then
  echo "macbook-file get $remote <tmp>"
  echo "macbook-file ls Downloads   # the newest <kind>-$campaign*.json of each kind below"
  for kind in $kinds; do echo "macbook-file get Downloads/$kind-$campaign.json <tmp>"; done
  exit 0
fi

tmp="$(mktemp -d "${TMPDIR:-/tmp}/lab-collect.XXXXXX")"
trap 'rm -rf "$tmp"' EXIT
macbook-file get "$remote" "$tmp"
[[ -f "$tmp/owner/done.json" ]] || { echo "collect-owner: the run on the MacBook has not finished (no done.json)" >&2; exit 1; }
listing="$(macbook-file ls Downloads)"
for kind in $kinds; do
  # a second Save is "name (1).json" or "name-2.json": the newest wins. Lines are "modified bytes path".
  path="$(grep -E "(^|[ /])$kind-${campaign//./[.]}( ?\([0-9]+\)|-[0-9]+)?[.]json$" <<<"$listing" | sort | tail -n 1 | sed -E "s/.*($kind-.*[.]json)$/\1/" || true)"
  if [[ -z "$path" ]]; then
    echo "collect-owner: no $kind-$campaign.json in the MacBook's Downloads yet"
    continue
  fi
  mkdir -p "$tmp/$kind"
  macbook-file get "Downloads/$path" "$tmp/$kind"
  mkdir -p "$dir/rating"
  cp "$tmp/$kind/$path" "$dir/rating/$kind.json"
done

# owner/ and its env files are wholly the MacBook's: replaced, so that pack never appends a line twice
rm -rf "$dir/owner"
rm -f "$dir"/env/owner-*
mkdir -p "$dir/env"
if [[ -d "$tmp/owner/env" ]]; then cp -R "$tmp/owner/env/." "$dir/env/"; rm -rf "$tmp/owner/env"; fi
if [[ -d "$tmp/owner/frames" ]]; then
  rm -rf "$dir/frames/mac"
  mkdir -p "$dir/frames"
  mv "$tmp/owner/frames" "$dir/frames/mac"
fi
cp -R "$tmp/owner" "$dir/owner"
cargo run --quiet --locked --manifest-path "$root/harness/sampler/Cargo.toml" -- pack --campaign "$campaign" --results "$root/results"
echo "collect-owner: $dir"
