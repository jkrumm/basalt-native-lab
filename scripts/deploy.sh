#!/usr/bin/env bash
# deploy.sh [id...]   make deploy: the Mac part (scripts/mac-deploy.sh), then the iPhone part (scripts/ios-deploy.sh).
#                     ARMS=ids may mix Mac and iPhone arms; a platform none of them names is not touched, and no ARMS
#                     means every arm of both. The Mac part decides the exit code; an unreachable phone never fails the
#                     deploy, a failed iPhone build or install does when the Mac part passed.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
arms="$here/arms.sh"
given=0
for a in "$@"; do
  for id in ${a//,/ }; do
    given=1
    "$arms" field "$id" platform >/dev/null # an unknown id fails here, before anything is built
  done
done
mac=()
ios=()
if (( given )); then
  while IFS= read -r id; do mac+=("$id"); done < <("$arms" pick macos "$@")
  while IFS= read -r id; do ios+=("$id"); done < <("$arms" pick ios "$@")
fi
mac_rc=0
ios_rc=0
if (( ! given || ${#mac[@]} > 0 )); then
  "$here/mac-deploy.sh" run ${mac[@]+"${mac[@]}"} || mac_rc=$?
fi
if (( ! given || ${#ios[@]} > 0 )); then
  "$here/ios-deploy.sh" run ${ios[@]+"${ios[@]}"} || ios_rc=$?
fi
if (( mac_rc != 0 )); then exit "$mac_rc"; fi
exit "$ios_rc"
