#!/usr/bin/env bash
# Hermetic check of session-run.sh's trace hygiene: the recording and its scratch stay in the run's directory, and a
# finished or a killed run leaves nothing in TMPDIR. The probe and xctrace are stand-ins: no GUI, no build, no Apple slot.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
tmp="$(mktemp -d "${TMPDIR:-/tmp}/session-run-test.XXXXXX")"
trap 'rm -rf "$tmp"' EXIT
fail() { echo "session-run.test: $*" >&2; exit 1; }
mkdir -p "$tmp/bin" "$tmp/probe" "$tmp/usertmp"
cat >"$tmp/probe/session-probe" <<'SH'
#!/usr/bin/env bash
# Stand-in probe: writes the one line of its log that the summary reads.
log=""; prev=""
for a in "$@"; do [[ "$prev" == --log ]] && log="$a"; prev="$a"; done
echo 'locked=0' >"$log"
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
    if [[ -n "${STUB_HANG:-}" ]]; then touch "$HANG_STARTED"; sleep 5; fi
    ;;
  export) echo '<trace-query-result/>' ;;
esac
exit 0
SH
chmod +x "$tmp/probe/session-probe" "$tmp/bin/xctrace"

SESSION_PROBE_HOME="$tmp/probe" TMPDIR="$tmp/usertmp" PATH="$tmp/bin:$PATH" bash "$here/session-run.sh" bare 1 "$tmp/out/run1" >"$tmp/run1.log" 2>&1 \
  || { cat "$tmp/run1.log" >&2; fail "a probe run failed"; }
[[ -z "$(ls -A "$tmp/usertmp")" ]] || fail "a finished run left TMPDIR: $(ls -A "$tmp/usertmp")"
[[ ! -e "$tmp/out/run1/hitches.trace" && ! -e "$tmp/out/run1/xctrace-tmp" ]] || fail "a finished run keeps its trace"
grep -q '^locked=0' "$tmp/out/run1/summary.txt" || fail "no summary.txt from the run"

rm -f "$tmp/hang-started"
STUB_HANG=1 HANG_STARTED="$tmp/hang-started" SESSION_PROBE_HOME="$tmp/probe" TMPDIR="$tmp/usertmp" PATH="$tmp/bin:$PATH" \
  bash "$here/session-run.sh" bare 1 "$tmp/out/run2" >"$tmp/run2.log" 2>&1 &
pid=$!
for _ in $(seq 1 100); do [[ -e "$tmp/hang-started" ]] && break; sleep 0.1; done
[[ -e "$tmp/hang-started" ]] || fail "the killed run never reached its recording"
kill -TERM "$pid"
wait "$pid" || true
[[ -z "$(ls -A "$tmp/usertmp")" ]] || fail "a killed run left TMPDIR: $(ls -A "$tmp/usertmp")"
[[ ! -e "$tmp/out/run2/hitches.trace" && ! -e "$tmp/out/run2/xctrace-tmp" ]] || fail "a killed run keeps its trace"
echo "session-run.test: ok"
