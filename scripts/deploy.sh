#!/usr/bin/env bash
# deploy.sh [id...]   make deploy: the Mac part (scripts/mac-deploy.sh), then the iPhone part (scripts/ios-deploy.sh).
#                     ARMS=ids may mix Mac and iPhone arms; a platform none of them names is not touched, and no ARMS
#                     means every arm of both. The Mac part decides the exit code; an unreachable phone never fails the
#                     deploy, a failed iPhone build or install does when the Mac part passed. A green run without ARMS records
#                     HEAD as deployed, one with ARMS records HEAD for each arm it named; lab-verify.sh version reads both.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
arms="$here/arms.sh"
# shellcheck source=lab-env.sh
source "$here/lab-env.sh"
# shellcheck source=lab-outbox.sh
source "$here/lab-outbox.sh"
LAB_REV="$("$arms" rev)" # one pin for the whole deploy: the Mac part, the iPhone part and the recorded HEAD read one commit
export LAB_REV
head_sha="$("$arms" sha)"
for a in "$@"; do
  for id in ${a//,/ }; do
    "$arms" field "$id" platform >/dev/null # an unknown id fails here, before anything is built
  done
done
# pick: the named arms of a platform, or all of them when none is named; a platform with no arm is not run
mac=()
ios=()
while IFS= read -r id; do mac+=("$id"); done < <("$arms" pick macos "$@")
while IFS= read -r id; do ios+=("$id"); done < <("$arms" pick ios "$@")
mac_rc=0
ios_rc=0
if (( ${#mac[@]} > 0 )); then
  "$here/mac-deploy.sh" run "${mac[@]}" || mac_rc=$?
fi
if (( ${#ios[@]} > 0 )); then
  "$here/ios-deploy.sh" run "${ios[@]}" || ios_rc=$?
fi
if (( mac_rc != 0 )); then exit "$mac_rc"; fi
if (( ios_rc == 0 )); then
  mkdir -p "$ARM_SHAS"
  if (( $# == 0 )); then
    echo "$head_sha" >"$DEPLOYED_SHA"
  else
    for id in ${mac[@]+"${mac[@]}"} ${ios[@]+"${ios[@]}"}; do
      echo "$head_sha" >"$ARM_SHAS/$id"
    done
  fi
fi
exit "$ios_rc"
