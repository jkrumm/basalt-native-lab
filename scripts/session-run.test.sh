#!/usr/bin/env bash
# Hermetic check of session-run.sh's trace hygiene: the recording's scratch goes to a folder of the run's own, which a
# finished, failed or killed run removes; the trace stays only with --keep-trace. The probe and xctrace are stand-ins: no GUI, no build, no Apple slot.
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
mkdir -p "$tmp/bin" "$tmp/probe" "$tmp/usertmp" "$tmp/usercache"
export XCTRACE_TMP_ROOT="$tmp/usertmp" XCTRACE_CACHE_ROOT="$tmp/usercache"
cat >"$tmp/probe/session-probe" <<'SH'
#!/usr/bin/env bash
# Stand-in probe: writes the one line of its log that the summary reads.
log=""; prev=""; stall=""
for a in "$@"; do [[ "$prev" == --log ]] && log="$a"; [[ "$a" == --stall ]] && stall=1; prev="$a"; done
echo 'locked=0' >"$log"
# The hitches run's probe stops itself and stays stopped, as the probe xctrace launched is left behind on a real run.
[[ -z "$stall" ]] || { touch "$STUB_STOPPED"; kill -STOP $$; }
# An observe probe that outlives its run: it sleeps on, as an app LaunchServices started does.
if [[ -z "$stall" && -n "${STUB_LINGER:-}" ]]; then echo $$ >"$STUB_LINGER"; sleep 30; fi
SH
cat >"$tmp/bin/xctrace" <<'SH'
#!/usr/bin/env bash
# Stand-in xctrace: record makes the bundle and leaves its scratch where the real one does, in the user's temp folder moved
# by DIRHELPER_USER_DIR_SUFFIX, whatever TMPDIR says; STUB_HANG holds it open until killed, STUB_FAIL fails it.
case "$1" in
  record)
    out=""; prev=""
    for a in "$@"; do [[ "$prev" == --output ]] && out="$a"; prev="$a"; done
    mkdir -p "$out"
    printf 'scratch\n' >"$XCTRACE_TMP_ROOT/${DIRHELPER_USER_DIR_SUFFIX:-}/instruments-stub.ktrace"
    printf '%s\n' "${DIRHELPER_USER_DIR_SUFFIX:-none}" >>"$XCTRACE_TMP_ROOT/../suffixes"
    [[ -z "${STUB_FAIL:-}" ]] || exit 1
    if [[ -n "${STUB_SEGV:-}" && ! -e "$STUB_SEGV" ]]; then touch "$STUB_SEGV"; kill -SEGV $$; fi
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
  export)
    case "$*" in
      *time-info*) echo '<mach-continuous-time>0</mach-continuous-time><mach-timebase-info-field>1</mach-timebase-info-field><mach-timebase-info-field>1</mach-timebase-info-field>' ;;
      *) echo '<trace-query-result/>' ;;
    esac ;;
esac
exit 0
SH
# Stand-in open -W: as LaunchServices, it runs the app outside itself, so the app outlives this process.
cat >"$tmp/bin/open" <<'SH'
#!/usr/bin/env bash
app=(); after=0
for a in "$@"; do if [[ $after == 1 ]]; then app+=("$a"); elif [[ "$a" == --args ]]; then after=1; fi; done
echo $$ >"$STUB_OPEN_PID"
"$SESSION_PROBE_HOME/session-probe" "${app[@]}" >/dev/null 2>&1 &
wait
SH
chmod +x "$tmp/probe/session-probe" "$tmp/bin/xctrace" "$tmp/bin/open"
# Without `factory` (the MacBook, hosted CI) the slot is the bare command, and the script must not re-enter it forever.
env -u LAB_APPLE_SLOT STUB_PID="$tmp/pidn" STUB_STOPPED="$tmp/stoppedn" SESSION_PROBE_HOME="$tmp/probe" TMPDIR="$tmp/usertmp" PATH="$tmp/bin:/usr/bin:/bin" \
  perl -e 'alarm 60; exec @ARGV' /bin/bash "$here/session-run.sh" bare 1 "$tmp/out/runn" >"$tmp/runn.log" 2>&1 || { cat "$tmp/runn.log" >&2; fail "a run on a host without factory failed"; }
# Stand-in factory: records the slot it was asked for and runs the command.
cat >"$tmp/bin/factory" <<'SH'
#!/usr/bin/env bash
echo "$*" >>"$STUB_SLOT_LOG"
# A taken slot: a caller that would wait for it is a failure, one that asks once gets 75.
[[ -z "${STUB_SLOT_BUSY:-}" ]] || { [[ "${FACTORY_SLOT_WAIT_MS:-}" == 0 ]] && exit 75; exit 1; }
while [[ $# -gt 0 && "$1" != -- ]]; do shift; done
shift
exec "$@"
SH
chmod +x "$tmp/bin/factory"
# A run started outside the Apple slot takes it: a probe steals the front from another lane's GUI run.
env -u LAB_APPLE_SLOT APPLE_LOCK="$tmp/apple.lock" APPLE_WAIT_LOG="$tmp/apple-wait.log" STUB_SLOT_LOG="$tmp/slot.log" \
  STUB_PID="$tmp/pid0" STUB_STOPPED="$tmp/stopped0" SESSION_PROBE_HOME="$tmp/probe" TMPDIR="$tmp/usertmp" PATH="$tmp/bin:$PATH" \
  bash "$here/session-run.sh" bare 1 "$tmp/out/run0" >"$tmp/run0.log" 2>&1 || { cat "$tmp/run0.log" >&2; fail "a run outside the slot failed"; }
grep -q '^slot run --name basalt-native-lab-apple ' "$tmp/slot.log" 2>/dev/null || fail "a run outside the Apple slot did not take it"
export LAB_APPLE_SLOT=1   # the runs below are about the trace and the probes, not the slot
# Another run's probe, stopped the same way: the runs below must leave it alone.
mkdir -p "$tmp/other"
STUB_STOPPED="$tmp/stopped-other" "$tmp/probe/session-probe" --log "$tmp/other/stall.log" --stall &
other=$!
for _ in $(seq 1 50); do [[ -e "$tmp/stopped-other" ]] && break; sleep 0.1; done
[[ -e "$tmp/stopped-other" ]] || fail "the other run's stand-in did not stop"

STUB_PID="$tmp/pid1" STUB_STOPPED="$tmp/stopped1" SESSION_PROBE_HOME="$tmp/probe" TMPDIR="$tmp/usertmp" PATH="$tmp/bin:$PATH" bash "$here/session-run.sh" bare 1 "$tmp/out/run1" >"$tmp/run1.log" 2>&1 \
  || { cat "$tmp/run1.log" >&2; fail "a probe run failed"; }
[[ -z "$(ls -A "$tmp/usertmp")" ]] || fail "a finished run left TMPDIR: $(ls -A "$tmp/usertmp")"
[[ -z "$(ls -A "$tmp/usercache")" ]] || fail "a finished run left its cache folder: $(ls -A "$tmp/usercache")"
grep -q '^basalt-lab-xctrace-' "$tmp/suffixes" || fail "the recording had no folder of its own: $(cat "$tmp/suffixes")"
[[ ! -e "$tmp/out/run1/hitches.trace" ]] || fail "a finished run keeps its trace"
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
[[ ! -e "$tmp/out/run2/hitches.trace" ]] || fail "a killed run keeps its trace"
[[ -e "$tmp/pid2" ]] || fail "the killed run's xctrace stand-in launched no probe"
gone "$(cat "$tmp/pid2")" || fail "a killed run left its probe behind (pid $(cat "$tmp/pid2"))"
alive "$other" || fail "a killed run ended another run's probe"
# Bundle mode, interrupted as a terminal does it: the run and its open(1) are signalled, the app it started is not.
rm -f "$tmp/linger-pid" "$tmp/open-pid"
mkdir -p "$tmp/probe/SessionProbe.app/Contents/MacOS"
cp "$tmp/probe/session-probe" "$tmp/probe/SessionProbe.app/Contents/MacOS/SessionProbe"
STUB_LINGER="$tmp/linger-pid" STUB_OPEN_PID="$tmp/open-pid" SESSION_PROBE_HOME="$tmp/probe" TMPDIR="$tmp/usertmp" PATH="$tmp/bin:$PATH" \
  bash "$here/session-run.sh" bundle 1 "$tmp/out/run3" >"$tmp/run3.log" 2>&1 &
pid=$!
for _ in $(seq 1 100); do [[ -s "$tmp/linger-pid" && -s "$tmp/open-pid" ]] && break; sleep 0.1; done
[[ -s "$tmp/linger-pid" ]] || fail "the app's observe probe never started"
kill -TERM "$(cat "$tmp/open-pid")" "$pid" 2>/dev/null
wait "$pid" || true
gone "$(cat "$tmp/linger-pid")" || fail "an interrupted bundle run left its app's probe behind (pid $(cat "$tmp/linger-pid"))"

# A recording that fails leaves no folder either.
STUB_FAIL=1 STUB_PID="$tmp/pid4" STUB_STOPPED="$tmp/stopped4" SESSION_PROBE_HOME="$tmp/probe" TMPDIR="$tmp/usertmp" PATH="$tmp/bin:$PATH" \
  bash "$here/session-run.sh" bare 1 "$tmp/out/run4" >"$tmp/run4.log" 2>&1 || true
[[ -z "$(ls -A "$tmp/usertmp")$(ls -A "$tmp/usercache")" ]] || fail "a failed recording left its folder: $(ls -A "$tmp/usertmp")"

# xctrace crashing while it records costs one more recording, and only one.
: >"$tmp/suffixes"
STUB_SEGV="$tmp/segv" STUB_PID="$tmp/pid8" STUB_STOPPED="$tmp/stopped8" SESSION_PROBE_HOME="$tmp/probe" TMPDIR="$tmp/usertmp" PATH="$tmp/bin:$PATH" \
  bash "$here/session-run.sh" bare 1 "$tmp/out/run8" >"$tmp/run8.log" 2>&1 || { cat "$tmp/run8.log" >&2; fail "a run whose xctrace crashed once failed"; }
[[ $(grep -c . "$tmp/suffixes") == 2 ]] || fail "a crashed recording was not repeated once: $(cat "$tmp/suffixes")"
grep -q '^hitches=0/0 ' "$tmp/out/run8/summary.txt" || fail "the repeated recording was not counted: $(cat "$tmp/out/run8/summary.txt")"
[[ -z "$(ls -A "$tmp/usertmp")$(ls -A "$tmp/usercache")" ]] || fail "a repeated recording left its folder: $(ls -A "$tmp/usertmp")"

# --keep-trace: the trace stays and its path is printed; the scratch goes all the same.
STUB_PID="$tmp/pid5" STUB_STOPPED="$tmp/stopped5" SESSION_PROBE_HOME="$tmp/probe" TMPDIR="$tmp/usertmp" PATH="$tmp/bin:$PATH" \
  bash "$here/session-run.sh" bare 1 "$tmp/out/run5" --keep-trace >"$tmp/run5.log" 2>&1 || { cat "$tmp/run5.log" >&2; fail "a kept run failed"; }
[[ -d "$tmp/out/run5/hitches.trace" ]] || fail "--keep-trace did not keep the trace"
grep -q "kept trace: .*/run5/hitches.trace" "$tmp/run5.log" || fail "--keep-trace did not print the path"
[[ -z "$(ls -A "$tmp/usertmp")$(ls -A "$tmp/usercache")" ]] || fail "a kept run left its scratch: $(ls -A "$tmp/usertmp")"

# The next run removes what a run killed outright left: this prefix, over an hour old, held by nobody.
for d in basalt-lab-xctrace-stale basalt-lab-xctrace-held basalt-lab-xctrace-fresh other-stale; do
  mkdir -p "$tmp/usertmp/$d"
  : >"$tmp/usertmp/$d/instruments-stub.ktrace"
done
touch -t 202001010000 "$tmp/usertmp/basalt-lab-xctrace-stale" "$tmp/usertmp/basalt-lab-xctrace-held" "$tmp/usertmp/other-stale"
sleep 30 3<"$tmp/usertmp/basalt-lab-xctrace-held/instruments-stub.ktrace" &
holder=$!
STUB_PID="$tmp/pid6" STUB_STOPPED="$tmp/stopped6" SESSION_PROBE_HOME="$tmp/probe" TMPDIR="$tmp/usertmp" PATH="$tmp/bin:$PATH" \
  bash "$here/session-run.sh" bare 1 "$tmp/out/run6" >"$tmp/run6.log" 2>&1 || { cat "$tmp/run6.log" >&2; fail "the sweeping run failed"; }
kill "$holder"
wait "$holder" 2>/dev/null || true
[[ "$(ls "$tmp/usertmp" | tr '\n' ' ')" == "basalt-lab-xctrace-fresh basalt-lab-xctrace-held other-stale " ]] \
  || fail "the sweep of killed runs: left $(ls "$tmp/usertmp" | tr '\n' ' ')"
rm -rf "${tmp:?}"/usertmp/*

# A signal to session-check alone waits for its run: the check exits only after the observe probe has ended.
rm -f "$tmp/linger-pid"
STUB_LINGER="$tmp/linger-pid" SESSION_OUT="$tmp/out/check1" SESSION_PROBE_HOME="$tmp/probe" TMPDIR="$tmp/usertmp" PATH="$tmp/bin:$PATH" \
  bash "$here/session-check.sh" bare >"$tmp/check1.log" 2>&1 &
pid=$!
for _ in $(seq 1 100); do [[ -s "$tmp/linger-pid" ]] && break; sleep 0.1; done
[[ -s "$tmp/linger-pid" ]] || fail "the check's observe probe never started"
kill -TERM "$pid"
wait "$pid" || true
gone "$(cat "$tmp/linger-pid")" || fail "an interrupted check left its probe behind (pid $(cat "$tmp/linger-pid"))"
# session-check takes --keep-trace without a mode: the run keeps its trace and the check does not report a failed run.
rm -rf "${tmp:?}"/usertmp/*
STUB_PID="$tmp/pid7" STUB_STOPPED="$tmp/stopped7" SESSION_OUT="$tmp/out/check2" SESSION_PROBE_HOME="$tmp/probe" TMPDIR="$tmp/usertmp" PATH="$tmp/bin:$PATH" \
  bash "$here/session-check.sh" --keep-trace >"$tmp/check2.log" 2>&1 || true
grep -q "probe run failed" "$tmp/check2.log" && fail "session-check --keep-trace did not reach the run: $(cat "$tmp/check2.log")"
[[ -d "$tmp/out/check2/hitches.trace" ]] || fail "session-check --keep-trace kept no trace"
grep -q 'why  hitches: the probe logged no stall' "$tmp/check2.log" || fail "a red hitches line gave no reason: $(cat "$tmp/check2.log")"
# The doctor's probe takes the front too: it runs in the Apple slot, and is skipped, not waited for, while that is held.
doctor() {
  rm -f "$tmp/open-pid"
  env -u LAB_APPLE_SLOT APPLE_LOCK="$tmp/doctor.lock" APPLE_WAIT_LOG="$tmp/apple-wait.log" STUB_SLOT_LOG="$tmp/doctor-slot.log" \
    STUB_OPEN_PID="$tmp/open-pid" SESSION_PROBE_HOME="$tmp/probe" TMPDIR="$tmp/usertmp" PATH="$tmp/bin:$PATH" bash "$here/doctor.d/session.sh" >"$tmp/doctor.log" 2>&1
}
doctor || fail "the doctor's probe failed: $(cat "$tmp/doctor.log")"
[[ -e "$tmp/open-pid" ]] || fail "the doctor ran no probe with the slot free: $(cat "$tmp/doctor.log")"
grep -q '^slot run --name basalt-native-lab-apple ' "$tmp/doctor-slot.log" 2>/dev/null || fail "the doctor's probe did not take the Apple slot"
STUB_SLOT_BUSY=1 doctor || fail "a skipped doctor probe failed the doctor: $(cat "$tmp/doctor.log")"
[[ ! -e "$tmp/open-pid" ]] || fail "the doctor ran its probe without a factory slot"
grep -q '^session: probe skipped, the Apple slot is taken' "$tmp/doctor.log" || fail "the doctor would wait for a taken factory slot: $(cat "$tmp/doctor.log")"
if command -v lockf >/dev/null 2>&1; then
  lockf "$tmp/doctor.lock" sh -c 'touch "$1"; sleep 20' sh "$tmp/held" &
  holder=$!
  for _ in $(seq 1 50); do [[ -e "$tmp/held" ]] && break; sleep 0.1; done
  [[ -e "$tmp/held" ]] || fail "the lock holder never started"
  doctor || fail "a skipped doctor probe failed the doctor: $(cat "$tmp/doctor.log")"
  [[ ! -e "$tmp/open-pid" ]] || fail "the doctor ran its probe while another run held the Apple lock"
  grep -q '^session: probe skipped' "$tmp/doctor.log" || fail "a skipped probe was not reported: $(cat "$tmp/doctor.log")"
  kill "$holder" 2>/dev/null
  wait "$holder" 2>/dev/null || true
fi
echo "session-run.test: ok"
