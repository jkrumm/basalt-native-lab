#!/usr/bin/env bash
# Re-runs a failed Actions run once when every job that did not pass never got a hosted runner.
# Usage: rerun-unacquired.sh <owner/repo> <run-id>; DRY_RUN=1 prints the decision and re-runs nothing.
set -euo pipefail

repo=${1:?usage: rerun-unacquired.sh <owner/repo> <run-id>}
run=${2:?usage: rerun-unacquired.sh <owner/repo> <run-id>}

skip() {
  echo "rerun-unacquired: run $run: no re-run: $1"
  exit 0
}

meta=$(gh api "repos/$repo/actions/runs/$run")
attempt=$(jq -r .run_attempt <<<"$meta")
conclusion=$(jq -r .conclusion <<<"$meta")
[ "$attempt" = 1 ] || skip "attempt $attempt, only the first is re-run"
case "$conclusion" in failure | startup_failure) ;; *) skip "conclusion $conclusion" ;; esac

jobs=$(gh api "repos/$repo/actions/runs/$run/attempts/1/jobs?per_page=100")
bad=$(jq -c '.jobs[] | select(.conclusion != "success" and .conclusion != "skipped")' <<<"$jobs")
[ -n "$bad" ] || skip "no failed job"

while IFS= read -r job; do
  id=$(jq -r .id <<<"$job")
  name=$(jq -r .name <<<"$job")
  ran=$(jq -r '(.steps | length) > 0 or (.runner_id // 0) != 0' <<<"$job")
  [ "$ran" = false ] || skip "job $name ran"
  notes=$(gh api "repos/$repo/check-runs/$id/annotations")
  jq -e 'any(.[]; .message | test("not acquired by Runner"))' <<<"$notes" >/dev/null ||
    skip "job $name has no runner acquisition annotation"
done <<<"$bad"

if [ -n "${DRY_RUN:-}" ]; then
  echo "rerun-unacquired: run $run: would re-run the failed jobs"
  exit 0
fi
echo "rerun-unacquired: run $run: re-running the failed jobs"
gh run rerun "$run" --repo "$repo" --failed
