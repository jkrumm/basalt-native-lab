#!/usr/bin/env bash
# make doctor: the docs the arms read exist, then every scripts/doctor.d/*.sh runs. A failing check names itself; the last
# line is `doctor: ok` only when all pass.
set -u
cd "$(dirname "${BASH_SOURCE[0]}")/.."
rc=0
for f in docs/PROTOCOL.md docs/SPEC.md; do
  [[ -f "$f" ]] || { echo "doctor: $f missing"; rc=1; }
done
for f in scripts/doctor.d/*.sh; do
  [[ -f "$f" ]] || continue
  bash "$f" || { echo "doctor: $(basename "$f") reported failures"; rc=1; }
done
if [[ "$rc" == 0 ]]; then echo "doctor: ok"; else echo "doctor: failing"; fi
exit "$rc"
