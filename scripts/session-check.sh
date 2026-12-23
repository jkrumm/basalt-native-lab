#!/usr/bin/env bash
# The session gate: can this host's GUI session run a window, input, capture and a hitch instrument?
# Exits 0 exactly when occlusion=visible, displaylink_hz >= 110, events=100/100, capture has distinct non-blank
# frames and the counted hitches are within 10 % of the logged stalls (docs/spikes/session.md).
# Observes the lock state, never changes it.
#   scripts/session-check.sh [bundle|bare] [--keep-trace]
set -uo pipefail
mode=bundle
case "${1:-}" in bundle|bare) mode=$1; shift ;; esac
root=$(cd "$(dirname "$0")/.." && pwd)
out=${SESSION_OUT:-$(mktemp -d "${TMPDIR:-/tmp}/session-check.XXXXXX")}

# A trap waits for the run in progress: the run ends its probes on its own exit, and this script exits only after that.
trap 'exit 130' INT
trap 'exit 143' TERM
"$root/scripts/session-run.sh" "$mode" 40 "$out" "$@" >/dev/null || { echo "session-check: probe run failed (see $out)" >&2; exit 2; }
summary=$out/summary.txt

val() { grep -E "^$1=" "$summary" | head -1 | sed -E "s/^$1=([^ ]*).*/\1/"; }
fail=0
check() { # <name> <ok 0|1> <detail>
  if [ "$2" = 0 ]; then echo "session-check: ok   $1 ($3)"; else echo "session-check: FAIL $1 ($3)"; fail=1; fi
}

occ=$(val occlusion); hz=$(val displaylink_hz); ev=$(val events); cap=$(val capture); hit=$(val hitches)
locked=$(val locked)
echo "session-check: locked=${locked:-?} (observed, not gated)"
check occlusion "$([ "$occ" = visible ] && echo 0 || echo 1)" "${occ:-none}"
check displaylink_hz "$(awk -v h="${hz:-0}" 'BEGIN{print (h>=110)?0:1}')" "${hz:-none}"
check events "$([ "$ev" = 100/100 ] && echo 0 || echo 1)" "${ev:-none}"
capline=$(grep -E '^capture=' "$summary" | head -1)
nb=$(sed -nE 's/.* nonblank_distinct=([0-9]+).*/\1/p' <<<"$capline"); bl=$(sed -nE 's/.* blank=([0-9]+).*/\1/p' <<<"$capline")
check capture "$([ "$cap" = ok ] && [ "${nb:-0}" -ge 10 ] && [ "${bl:-1}" = 0 ] && echo 0 || echo 1)" "${cap:-none} nonblank_distinct=${nb:-0} blank=${bl:-?}"
h=${hit%%/*}; s=${hit##*/}
hok=$(awk -v h="${h:-0}" -v s="${s:-0}" 'BEGIN{d=h-s; if(d<0)d=-d; print (s>0 && h>=0 && d<=0.1*s)?0:1}')
check hitches "$hok" "${hit:-none}"
# A red hitches line says why: the count includes every hitch in the stall window, so a loaded host adds its own.
if [ "$hok" != 0 ]; then
  line=$(grep -E '^hitches=' "$summary" | head -1)
  matched=$(sed -nE 's/.* matched=([0-9]+).*/\1/p' <<<"$line"); extra=$(sed -nE 's/.* extra=([0-9]+).*/\1/p' <<<"$line")
  load="load $(uptime | sed -E 's/.*load averages?: *//') on $(getconf _NPROCESSORS_ONLN) cores"
  if [ -z "$matched" ]; then
    why="no readable recording (see xctrace.txt and hitches-err.txt)"
  elif [ "${s:-0}" = 0 ]; then
    why="the probe logged no stall (see stall.log)"
  elif (( matched * 10 >= s * 9 && extra > 0 )); then
    why="host noise: $matched of $s stalls seen, plus $extra hitches no stall explains; $load. Rerun on a quiet host"
  else
    why="$matched of $s stalls matched, $extra hitches no stall explains; $load"
  fi
  echo "session-check: why  hitches: $why"
fi
echo "session-check: logs in $out"
exit $fail
