#!/usr/bin/env bash
# Hermetic check of session-run.sh's trace hygiene: the recording and its scratch stay in the run's directory, and a
# finished or a killed run leaves nothing in TMPDIR. The probe and xctrace are stand-ins: no GUI, no build, no Apple slot.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
tmp="$(mktemp -d "${TMPDIR:-/tmp}/session-run-test.XXXXXX")"
trap '[[ -z "${other:-}" ]] || kill -KILL "$other" 2>/dev/null; rm -rf "$tmp"' EXIT
fail() { echo "session-run.test: $*" >&2; exit 1; }
alive() { # <pid>: there, and not a zombie
  local s
  s=$(ps -o stat= -p "$1" 2>/dev/null) || true
  [[ -n "$s" && "$s" != Z* ]]
}
gone() { # <pid>: ends within about five seconds
  local _
  for _ in $(seq 1 50); do alive "$1" || return 0; sleep 0.1; done
  return 1
}
mkdir -p "$tmp/bin" "$tmp/probe" "$tmp/usertmp"
cat >"$tmp/probe/session-probe" <<'SH'
#!/usr/bin/env bash
# Stand-in probe: writes the one line of its log that the summary reads.
log=""; prev=""; stall=""
for a in "$@"; do [[ "$prev" == --log ]] && log="$a"; [[ "$a" == --stall ]] && stall=1; prev="$a"; done
echo 'locked=0' >"$log"
# The hitches run's probe stops itself and stays stopped, as the probe xctrace launched is left behind on a real run.
[[ -z "$stall" ]] || { touch "$STUB_STOPPED"; kill -STOP $$; }
SH
cat >"$tmp/bin/xctrace" <<'SH'
#!/usr/bin/env bash
# Stand-in xctrace: record makes the bundle and leaves a scratch file in TMPDIR; STUB_HANG holds it open until killed.
case "$1" in
  record)
    out=""; prev=""
    for a in "$@"; do [[ "$prev" == --output ]] && out="$a"; prev="$a"; done
    mkdir -p "$out"
    printf 'scratch\n' >"$TMPDIR/instruments-stub.ktrace"
    if [[ " $* " == *" --launch "* ]]; then
      # As the real xctrace does: the target is launched, and the recording ends with the target left behind.
      target=(); after=0
      for a in "$@"; do if [[ $after == 1 ]]; then target+=("$a"); elif [[ "$a" == -- ]]; then after=1; fi; done
      "${target[@]}" &
      echo $! >"$STUB_PID"
      for _ in $(seq 1 50); do [[ -e "$STUB_STOPPED" ]] && break; sleep 0.1; done
    fi
    if [[ -n "${STUB_HANG:-}" ]]; then touch "$HANG_STARTED"; sleep 5; fi
    ;;
  export) echo '<trace-query-result/>' ;;
esac
exit 0
SH
chmod +x "$tmp/probe/session-probe" "$tmp/bin/xctrace"
# Another run's probe, stopped the same way: the runs below must leave it alone.
mkdir -p "$tmp/other"
STUB_STOPPED="$tmp/stopped-other" "$tmp/probe/session-probe" --log "$tmp/other/stall.log" --stall &
other=$!
for _ in $(seq 1 50); do [[ -e "$tmp/stopped-other" ]] && break; sleep 0.1; done
[[ -e "$tmp/stopped-other" ]] || fail "the other run's stand-in did not stop"

STUB_PID="$tmp/pid1" STUB_STOPPED="$tmp/stopped1" SESSION_PROBE_HOME="$tmp/probe" TMPDIR="$tmp/usertmp" PATH="$tmp/bin:$PATH" bash "$here/session-run.sh" bare 1 "$tmp/out/run1" >"$tmp/run1.log" 2>&1 \
  || { cat "$tmp/run1.log" >&2; fail "a probe run failed"; }
[[ -z "$(ls -A "$tmp/usertmp")" ]] || fail "a finished run left TMPDIR: $(ls -A "$tmp/usertmp")"
[[ ! -e "$tmp/out/run1/hitches.trace" && ! -e "$tmp/out/run1/xctrace-tmp" ]] || fail "a finished run keeps its trace"
grep -q '^locked=0' "$tmp/out/run1/summary.txt" || fail "no summary.txt from the run"
[[ -e "$tmp/pid1" ]] || fail "the xctrace stand-in launched no probe"
gone "$(cat "$tmp/pid1")" || fail "a finished run left its probe behind (pid $(cat "$tmp/pid1"))"
alive "$other" || fail "a finished run ended another run's probe"

rm -f "$tmp/hang-started"
STUB_HANG=1 HANG_STARTED="$tmp/hang-started" STUB_PID="$tmp/pid2" STUB_STOPPED="$tmp/stopped2" SESSION_PROBE_HOME="$tmp/probe" TMPDIR="$tmp/usertmp" PATH="$tmp/bin:$PATH" \
  bash "$here/session-run.sh" bare 1 "$tmp/out/run2" >"$tmp/run2.log" 2>&1 &
pid=$!
for _ in $(seq 1 100); do [[ -e "$tmp/hang-started" ]] && break; sleep 0.1; done
[[ -e "$tmp/hang-started" ]] || fail "the killed run never reached its recording"
kill -TERM "$pid"
wait "$pid" || true
[[ -z "$(ls -A "$tmp/usertmp")" ]] || fail "a killed run left TMPDIR: $(ls -A "$tmp/usertmp")"
[[ ! -e "$tmp/out/run2/hitches.trace" && ! -e "$tmp/out/run2/xctrace-tmp" ]] || fail "a killed run keeps its trace"
[[ -e "$tmp/pid2" ]] || fail "the killed run's xctrace stand-in launched no probe"
gone "$(cat "$tmp/pid2")" || fail "a killed run left its probe behind (pid $(cat "$tmp/pid2"))"
alive "$other" || fail "a killed run ended another run's probe"
echo "session-run.test: ok"
