#!/usr/bin/env bash
# change-record.sh <arm> <base> <head> <started> <green> [fix-sha...]: writes results/change/<arm>.json, the change-cost
# record of C1 by the definition in spec/change.md. C1_SPEC_CORRECT=true|false says whether the first green already met
# SPEC C1 word for word. <arm> is the directory under arms/.
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

die() { echo "change-record: $*" >&2; exit 2; }

[[ $# -ge 5 ]] || die "usage: C1_SPEC_CORRECT=true|false change-record.sh <arm> <base> <head> <started> <green> [fix-sha...]"
arm="$1" base="$2" head="$3" started="$4" green="$5"
shift 5
case "${C1_SPEC_CORRECT:-}" in true | false) ;; *) die "set C1_SPEC_CORRECT to true or false" ;; esac

commit() { git -C "$root" rev-parse --verify --quiet "$1^{commit}" || die "no commit $1"; }
base="$(commit "$base")"
head="$(commit "$head")"
git -C "$root" merge-base --is-ancestor "$base" "$head" || die "base is not an ancestor of head"
dir="arms/$arm"
[[ "$arm" =~ ^[a-z]+$ ]] && git -C "$root" cat-file -e "$head:$dir" 2>/dev/null || die "no $dir at head"

minutes="$(jq -n --arg s "$started" --arg g "$green" '((($g | fromdateiso8601) - ($s | fromdateiso8601)) / 6 | round) / 10')" ||
  die "started and green are UTC times like 2026-01-31T12:00:00Z"
jq -en "$minutes > 0" >/dev/null || die "green is not after started"

# Lock, generated, native-project and token-output files; a file whose first lines say @generated counts as one too.
excluded() { # <rev> <path>
  case "/$2" in
    *.lock | */bun.lockb | */package-lock.json | */Package.resolved) return 0 ;;
    */generated/* | *.generated.* | *.gen.* | */gen/* | */uniwind-types.d.ts) return 0 ;;
    */.basalt/* | *.basalt.json | */basalt.tokens.* | */tokens.css | */accents.css | */BasaltTokens.swift) return 0 ;;
    *.xcodeproj/* | *.xcworkspace/* | /arms/expo/*/ios/Pods/* | /arms/expo/lab/ios/* | /arms/expo/lab/android/*) return 0 ;;
  esac
  local top
  top="$(git -C "$root" show "$1:$2" 2>/dev/null | head -n 3 || true)"
  [[ "$top" == *@generated* ]]
}

# The counted diff of the arm's directory between two commits, as one JSON object.
count() { # <from> <to>
  local files=0 added=0 removed=0 a d path rev stats
  stats="$(mktemp)"
  git -C "$root" diff --numstat -M -z "$1" "$2" -- "$dir" >"$stats"
  while IFS=$'\t' read -r -d '' a d path; do
    rev="$2"
    if [[ -z "$path" ]]; then # a rename: the old and the new path follow
      IFS= read -r -d '' _ # the old path
      IFS= read -r -d '' path
    fi
    git -C "$root" cat-file -e "$2:$path" 2>/dev/null || rev="$1"
    if excluded "$rev" "$path"; then continue; fi
    [[ "$a" != - ]] || a=0 d=0 # binary
    files=$((files + 1)) added=$((added + a)) removed=$((removed + d))
  done <"$stats"
  rm -f "$stats"
  jq -n "{files: $files, lines_added: $added, lines_removed: $removed, lines: ($added + $removed)}"
}

fixes='[]'
for sha in "$@"; do
  sha="$(commit "$sha")"
  [[ "$sha" != "$head" ]] && git -C "$root" merge-base --is-ancestor "$head" "$sha" || die "fix $sha does not come after head"
  counted="$(count "$sha^" "$sha")"
  fixes="$(jq --arg sha "$sha" --argjson c "$counted" '. + [{sha: $sha} + $c]' <<<"$fixes")"
done

counted="$(count "$base" "$head")"
jq -e '.files > 0' <<<"$counted" >/dev/null || die "no counted file of $dir changed between base and head"
out="${LAB_RESULTS:-$root/results}/change"
mkdir -p "$out"
jq -n --arg arm "$arm" --arg base "$base" --arg head "$head" --arg started "$started" --arg green "$green" \
  --argjson minutes "$minutes" --argjson c "$counted" --argjson ok "$C1_SPEC_CORRECT" --argjson fixes "$fixes" \
  '{arm: $arm, base: $base, started: $started, green: $green, head: $head, minutes: $minutes} + $c +
   {spec_correct_at_green: $ok, fixes: $fixes}' >"$out/$arm.json"
echo "$out/$arm.json"
