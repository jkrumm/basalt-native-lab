#!/usr/bin/env bash
# mac-notarize.sh <tag> [id...]   make notarize TAG=campaign-<n> [ARMS=id,id]
# For each Mac arm, one at a time: make sure the built app is this commit's Developer ID signed build, submit it to the
# notary service inside the Apple slot and wait, read the verdict (notarytool exits 0 on Invalid: anything but Accepted
# fails), staple, require Gatekeeper to say "Notarized Developer ID", then push the stapled app like a deploy does.
# Writes results/<tag>/notarize.json: per arm the version, LabSha, submission id, verdict, seconds from submit to verdict
# (the wait for the Apple slot excluded) and the Gatekeeper source. The file is rewritten after every arm, so a failed arm leaves the ones before it recorded.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$here/.." && pwd)"
# shellcheck source=lab-env.sh
source "$here/lab-env.sh"
# shellcheck source=apple-credentials.sh
source "$here/apple-credentials.sh"
arms="$here/arms.sh"

die() { echo "mac-notarize: $*" >&2; exit 1; }

# The slot step: upload and wait for one verdict. $1 zip, $2 file for the submit json.
if [[ "${1:-}" == __submit ]]; then
  load_notary_credentials
  trap 'rm -f "$ASC_KEY_FILE"' EXIT
  started="$(date +%s)"
  xcrun notarytool submit "$2" --key "$ASC_KEY_FILE" --key-id "$ASC_KEY_ID" --issuer "$ASC_ISSUER_ID" \
    --wait --timeout "${NOTARY_TIMEOUT:-40m}" --output-format json >"$3"
  echo $(( $(date +%s) - started )) >"$3.seconds"
  exit 0
fi

tag="${1:?usage: mac-notarize.sh campaign-<n> [id...]}"
[[ "$tag" =~ ^campaign-[0-9]+$ ]] || die "the tag is campaign-<n>, got $tag"
shift
ids="$("$arms" select "$@")"
[[ -n "$ids" ]] || die "no Mac arms"

results="$root/results/$tag"
report="$results/notarize.json"
work="$(mktemp -d "${TMPDIR:-/tmp}/lab-notarize.XXXXXX")"
trap 'rm -rf "$work"' EXIT
mkdir -p "$results"
echo '{"tag":"'"$tag"'","arms":[]}' >"$report"

record() { # <json object of one arm>
  jq --argjson arm "$1" '.arms += [$arm]' "$report" >"$work/report.json" && mv "$work/report.json" "$report"
}

for id in $ids; do
  ver="$("$arms" version "$id")"
  app="$("$arms" app "$id")"
  "$here/mac-deploy.sh" build "$id"
  zip="$work/$id.zip"
  ditto -c -k --sequesterRsrc --keepParent "$app" "$zip"

  if ! "$here/apple-slot" "$here/mac-notarize.sh" __submit "$zip" "$work/$id.submit.json"; then
    record "$(jq -n --arg arm "$id" --arg v "$ver" '{arm: $arm, version: $v, status: "SubmitFailed"}')"
    die "$id: notarytool submit failed"
  fi
  seconds="$(cat "$work/$id.submit.json.seconds")" # upload to verdict, the wait for the Apple slot excluded
  status="$(jq -r .status "$work/$id.submit.json")"
  sub="$(jq -r .id "$work/$id.submit.json")"
  if [[ "$status" != Accepted ]]; then
    record "$(jq -n --arg arm "$id" --arg v "$ver" --arg s "$status" --arg sub "$sub" --argjson sec "$seconds" \
      '{arm: $arm, version: $v, submission: $sub, status: $s, seconds: $sec}')"
    echo "mac-notarize: $id verdict $status (submission $sub)" >&2
    load_notary_credentials
    xcrun notarytool log "$sub" --key "$ASC_KEY_FILE" --key-id "$ASC_KEY_ID" --issuer "$ASC_ISSUER_ID" >&2 || true
    rm -f "$ASC_KEY_FILE"
    die "$id was not accepted"
  fi

  # The ticket can lag the Accepted verdict: retry the staple.
  stapled=0
  for _ in 1 2 3 4 5; do
    if xcrun stapler staple "$app" >/dev/null 2>&1; then
      stapled=1
      break
    fi
    sleep 10
  done
  [[ "$stapled" == 1 ]] || die "$id: stapler could not attach the ticket"
  "$here/verify-signature.sh" "$app" --release
  gatekeeper="$(spctl --assess --type execute --verbose=4 "$app" 2>&1 | sed -n 's/^source=//p')"
  [[ "$gatekeeper" == "Notarized Developer ID" ]] || die "$id: Gatekeeper source is '$gatekeeper'"

  "$here/mac-deploy.sh" push "$id"
  record "$(jq -n --arg arm "$id" --arg v "$ver" --arg sha "$("$arms" sha)" --arg sub "$sub" --arg s "$status" \
    --arg g "$gatekeeper" --argjson sec "$seconds" \
    '{arm: $arm, version: $v, labsha: $sha, submission: $sub, status: $s, seconds: $sec, gatekeeper: $g}')"
  echo "$id $ver $status, $gatekeeper, ${seconds}s"
done
echo "mac-notarize: $report"
