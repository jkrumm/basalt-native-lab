#!/usr/bin/env python3
"""Count Animation Hitches in an xctrace trace against the stalls a probe logged.

  python3 -I scripts/session-hitches.py <hitches.trace> <stall.log>

Prints: hitches=<events>/<stalls> stalls_logged=<n> hitches_counted=<events> matched=<m> rows=<rows>
Only hitch rows of 25 ms or more count (3 frames at 120 Hz: a 40 ms stall costs 4; the 8 ms single-frame rows are
the jitter of a loaded host). A hitch event is a run of such rows less than 100 ms apart; events counted are those that
start inside the stall window (first logged stall - 100 ms .. last logged stall + 500 ms) on the trace clock. A stall
is matched when an event starts within 30 ms before .. 100 ms after it; extra events are hitches no stall explains.
The probe logs each stall with mach_continuous_time.
"""
import re
import subprocess
import sys

trace, stall_log = sys.argv[1], sys.argv[2]


def export(table):
    return subprocess.run(
        ["xctrace", "export", "--input", trace, "--xpath",
         f'/trace-toc/run[@number="1"]/data/table[@schema="{table}"]'],
        capture_output=True, text=True, check=True).stdout


info = export("time-info")
epoch_ticks = int(re.search(r"<mach-continuous-time[^>]*>(\d+)<", info).group(1))
numer, denom = (int(x) for x in re.findall(r"<mach-timebase-info-field[^>]*>(\d+)<", info)[:2])
epoch_ms = epoch_ticks * numer / denom / 1e6

stalls = []
for line in open(stall_log):
    m = re.match(r"stall n=\d+ mct_ms=([\d.]+)", line)
    if m:
        stalls.append(float(m.group(1)) - epoch_ms)

ids, rows = {}, []
for m in re.finditer(r"<row>(.*?)</row>", export("hitches"), re.S):
    row = m.group(1)
    start = int(re.search(r"<start-time[^>]*>(\d+)<", row).group(1)) / 1e6
    d = re.search(r'<duration id="(\d+)"[^>]*>(\d+)<', row)
    if d:
        ids[d.group(1)] = int(d.group(2)) / 1e6
        dur = ids[d.group(1)]
    else:
        dur = ids[re.search(r'<duration ref="(\d+)"', row).group(1)]
    rows.append((start, dur))
rows.sort()

# The same event definition as harness/ios-runner/Scripts/hitches.py: change both together.
MIN_MS = 25
events, last_end = [], -1e9
for start, dur in (r for r in rows if r[1] >= MIN_MS):
    if start - last_end > 100:
        events.append(start)
    last_end = max(last_end, start + dur)

if stalls:
    lo, hi = stalls[0] - 100, stalls[-1] + 500
    in_window = [e for e in events if lo <= e <= hi]
    counted = len(in_window)
    matched = sum(1 for s in stalls if any(s - 30 <= e <= s + 100 for e in events))
    extra = sum(1 for e in in_window if not any(s - 30 <= e <= s + 100 for s in stalls))
else:
    counted = matched = extra = 0
print(f"hitches={counted}/{len(stalls)} stalls_logged={len(stalls)} hitches_counted={counted} matched={matched} extra={extra} min_ms={MIN_MS}")
