#!/usr/bin/env bash
# hosted.sh: build and test the Apple parts the branch touches on GitHub's hosted Macs, so no landing gate compiles them on the
# dev host (`make hosted`, part of `make check-branch`). It pushes HEAD to a ref of its own, starts one workflow per touched
# arm (workflow_dispatch), waits for all of them and deletes the ref. Exit 0 only when every run is green; each green run leaves
# the stamps of scripts/changed.sh, and a green run of a workflow on the same commit is not started again.
# HOSTED_POLL: seconds between two looks (60). HOSTED_LIMIT: seconds to wait for all runs (14400). HOSTED_REQUEUE: seconds a
# red first attempt gets to be re-run (rerun-unacquired.yml, a job that never got a runner; 120).
# hosted.sh --since <ref>: starts nothing, prints the workflows whose files changed since <ref> (all where <ref> is unknown),
# for .github/workflows/full.yml.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
# `make check` exports LAB_ALL: a hosted run still follows the branch's own change, so it does not build every arm.
unset LAB_ALL CI

# <workflow>:<part of scripts/changed.sh>. A new Apple suite is a line here and a step of that workflow.
suites="arm-swift:ffi arm-swift:swift-mac arm-swift:swift-phone arm-swift:swift-testability arm-rune:rune arm-nsh:nsh
  arm-nitro:nitro arm-exact:exact-apple expo:expo expo:expo-testability tauri:tauri tauri:web apple:core-apple apple:labdrive"

die() { echo "hosted: $*" >&2; exit 1; }

# The stamps of one green workflow, at once: another one's red run keeps them.
prove() {
  local entry stamp
  for entry in "${stamps[@]}"; do
    stamp="${entry#*:}"
    [[ "${entry%%:*}" != "$1" || "$stamp" == - ]] || { mkdir -p "${stamp%/*}" && : >"$stamp"; }
  done
}

# One GitHub call, asked again while it fails: the account's rate limit is shared and passes within the hour.
ask() {
  local try
  for try in $(seq 1 60); do
    ! gh "$@" || return 0
    (( try < 60 )) && sleep "${HOSTED_RETRY:-60}"
  done
  return 1
}

since=""
if [[ "${1:-}" == --since ]]; then
  since="${2:?usage: hosted.sh --since <ref>}"
  if git rev-parse -q --verify "$since^{commit}" >/dev/null; then export LAB_BASE="$since"; else export LAB_ALL=1; fi
fi

stamps=() workflows=""
for suite in $suites; do
  workflow="${suite%:*}" part="${suite#*:}"
  stamp="$(scripts/changed.sh --need "$part" -- hosted "$workflow")"
  [[ -n "$stamp" ]] || continue
  stamps+=("$workflow:$stamp")
  [[ " $workflows " == *" $workflow "* ]] || workflows="$workflows $workflow"
done
if [[ -n "$since" ]]; then
  # shellcheck disable=SC2086 # a list of names
  echo $workflows
  exit 0
fi
[[ -n "$workflows" ]] || { echo "hosted: nothing of the branch needs a hosted Mac"; exit 0; }

dirty="$(git status --porcelain)" || die "git status failed"
[[ -z "$dirty" ]] || die "commit first: a hosted Mac builds the commit, not the working tree:
$dirty"
sha="$(git rev-parse HEAD)"
ref="hosted/${sha:0:12}-$$"
poll="${HOSTED_POLL:-60}"

pending="" pushed=""
# A stop in the middle cancels what still runs; the ref goes in every case.
cleanup() {
  local entry
  for entry in $pending; do gh run cancel "${entry#*:}" >/dev/null 2>&1 || true; done
  [[ -z "$pushed" ]] || git push -q origin ":refs/heads/$ref" || echo "hosted: delete the ref by hand: git push origin :$ref" >&2
}
trap cleanup EXIT
trap 'exit 143' INT TERM HUP

for workflow in $workflows; do
  green="$(ask run list --workflow "$workflow.yml" --commit "$sha" --status success --limit 1 --json url -q '.[].url')" ||
    die "cannot list the runs of $workflow"
  if [[ -n "$green" ]]; then
    echo "hosted: $workflow is green on this commit: $green"
    prove "$workflow"
    continue
  fi
  if [[ -z "$pushed" ]]; then
    git push -q origin "$sha:refs/heads/$ref" || die "cannot push $ref"
    pushed=1
  fi
  ask workflow run "$workflow.yml" --ref "$ref" >/dev/null || die "cannot start $workflow"
  id=""
  for _ in $(seq 1 30); do
    id="$(gh run list --workflow "$workflow.yml" --branch "$ref" --limit 1 --json databaseId -q '.[].databaseId')" || id=""
    [[ -z "$id" ]] || break
    sleep "${HOSTED_POLL:-5}"
  done
  [[ -n "$id" ]] || die "$workflow was started but no run of it showed up on $ref"
  pending="$pending $workflow:$id"
  echo "hosted: started $workflow, run $id (gh run view $id --web)"
done

red="" errors=0 deadline=$(( SECONDS + ${HOSTED_LIMIT:-14400} )) requeued=""
while [[ -n "$pending" ]]; do
  (( SECONDS < deadline )) || die "no answer within the limit, still running:$pending"
  sleep "$poll"
  left=""
  for entry in $pending; do
    workflow="${entry%:*}" id="${entry#*:}"
    # A failed look is not a red run: ask again, and give up only when GitHub stays unreadable.
    if ! state="$(gh run view "$id" --json status,conclusion,attempt -q '"\(.status) \(.conclusion) \(.attempt)"')"; then
      errors=$(( errors + 1 ))
      (( errors < 90 )) || die "cannot read the runs any more, left:$pending"
      left="$left $entry"
      continue
    fi
    errors=0
    read -r status conclusion attempt <<<"$state"
    if [[ "$status" != completed ]]; then left="$left $entry"
    elif [[ "$conclusion" == success ]]; then
      echo "hosted: $workflow is green"
      prove "$workflow"
    elif [[ "$attempt" == 1 && " $requeued " != *" $id "* ]]; then
      requeued="$requeued $id"
      sleep "${HOSTED_REQUEUE:-120}"
      left="$left $entry"
    else
      echo "hosted: $workflow is red ($conclusion): gh run view $id --log-failed" >&2
      red="$red $workflow"
    fi
  done
  pending="$left"
done
[[ -z "$red" ]] || die "red:$red"

echo "hosted: ok"
