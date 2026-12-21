#!/usr/bin/env bash
# lab-verify.sh [id...]   print each Mac arm as the MacBook holds it (arm, version, LabSha, quarantine); exit 1 when a
#                         Mac arm is missing or on another version than this checkout builds, or the MacBook does not answer.
#                         Then the iPhone table (scripts/ios-deploy.sh table): an away phone prints "iphone: unreachable
#                         (pending)" and does not fail. Named ids of one platform leave the other platform's part out
# lab-verify.sh json      the MacBook's installed.json on stdout ({"apps":[]} when nothing is installed yet)
# lab-verify.sh version   the LabSha of the newest install (make version), "none" and exit 1 without one
# Test seam: LAB_INSTALLED_JSON=<file> reads that file instead of the MacBook.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lab-env.sh
source "$here/lab-env.sh"

installed_json() {
  if [[ -n "${LAB_INSTALLED_JSON:-}" ]]; then
    cat "$LAB_INSTALLED_JSON"
    return
  fi
  local tmp out rc=0
  tmp="$(mktemp -d "${TMPDIR:-/tmp}/lab-verify.XXXXXX")"
  # shellcheck disable=SC2088  # macbook-file expands the ~ itself: it is the MacBook's home
  out="$(macbook-file get "~/Applications/Basalt Lab/installed.json" "$tmp" 2>&1)" || rc=$?
  if (( rc == 0 )); then
    cat "$tmp/installed.json"
  elif (( rc == 1 )) && grep -q notfound <<<"$out"; then
    echo '{"apps":[]}'
  else
    echo "lab-verify: the MacBook's installed.json could not be read (macbook-file exit $rc): $out" >&2
    rm -rf "$tmp"
    return 1
  fi
  rm -rf "$tmp"
}

verb="${1:-}"
case "$verb" in
  json) installed_json ;;
  version)
    sha="$(installed_json | jq -r '[.apps[]] | sort_by(.installed_at) | last | .labsha // empty')"
    echo "${sha:-none}"
    [[ -n "$sha" ]]
    ;;
  *)
    ids="$("$here/arms.sh" pick macos "$@")"
    ios_ids="$("$here/arms.sh" pick ios "$@")"
    stale=0
    if [[ -n "$ids" || $# -eq 0 ]]; then state="$(installed_json)"; fi
    for id in $ids; do
      key="$("$here/arms.sh" key "$id")"
      want="$("$here/arms.sh" version "$id")"
      row="$(jq -r --arg k "$key" '[.apps[] | select(.arm == $k)] | first // empty
        | "\(.version) \(.labsha) \(if .quarantine == "absent" then "false" else "true" end)"' <<<"$state")"
      if [[ -z "$row" ]]; then
        printf '%-12s not installed, expected %s  STALE\n' "$id" "$want"
        stale=1
        continue
      fi
      read -r have labsha quarantine <<<"$row"
      verdict=ok
      if [[ "$have" != "$want" ]]; then
        verdict="STALE, expected $want"
        stale=1
      fi
      printf '%-12s version=%s labsha=%s quarantine=%s  %s\n' "$id" "$have" "$labsha" "$quarantine" "$verdict"
    done
    if [[ -n "$ios_ids" ]]; then
      # shellcheck disable=SC2086  # ids are arm ids: no spaces, one word each
      "$here/ios-deploy.sh" table $ios_ids || stale=1
    fi
    exit "$stale"
    ;;
esac
