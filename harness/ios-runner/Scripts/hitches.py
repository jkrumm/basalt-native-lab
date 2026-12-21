#!/usr/bin/env python3
"""Count Animation Hitches inside a scenario's window, from an xctrace trace and the runner's ops.json.

  python3 -I hitches.py --trace T.trace --ops ops.json --out hitches.json [--table-out hitches.xml] [--process NAME]
  python3 -I hitches.py --info-xml info.xml --table-xml hitches.xml --ops ops.json --out hitches.json   (exported tables)

The window is the runner's marks scroll-start .. scroll-end, else the first op's start .. the last op's end. Both clocks are
mach_continuous_time: the trace's epoch (table time-info) converts its relative start times.
  hitch_ms   sum of the duration of every hitch row starting in the window
  ratio      hitch_ms / window seconds (ms of hitch per second)
  events     hitch rows of 25 ms or more, merged when less than 100 ms apart (the stall control counts these: a 40 ms
             stall is 4 frames at 120 Hz, the 8 ms single-frame rows are jitter)
  durations  the hitch rows of the window, ms
"""
import argparse
import json
import re
import subprocess
import sys

# The event definition (25 ms rows merged under 100 ms) and the epoch conversion match scripts/session-hitches.py: change both together.
MIN_EVENT_MS = 25
MERGE_GAP_MS = 100


def export(trace, table):
    xpath = f'/trace-toc/run[@number="1"]/data/table[@schema="{table}"]'
    return subprocess.run(["xctrace", "export", "--input", trace, "--xpath", xpath],
                          capture_output=True, text=True, check=True).stdout


def epoch_ms(info_xml):
    ticks = re.search(r"<mach-continuous-time[^>]*>(\d+)<", info_xml)
    base = re.findall(r"<mach-timebase-info-field[^>]*>(\d+)<", info_xml)
    if not ticks or len(base) < 2:
        raise SystemExit("hitches: no mach-continuous-time epoch in the trace's time-info table")
    return int(ticks.group(1)) * int(base[0]) / int(base[1]) / 1e6


def hitch_rows(table_xml, process=None):
    """(start_ms, duration_ms) per row, start relative to the trace start. A value repeats as an id/ref pair across rows
    (a system-wide row and one per process share start and duration). With process, only rows of a process whose name
    contains it."""
    seen = {}

    def value(row, tag):
        m = re.search(rf'<{tag}\s+id="(\d+)"[^>]*>([^<]*)<', row)
        if m:
            seen[(tag, m.group(1))] = m.group(2)
            return m.group(2)
        m = re.search(rf'<{tag}\s+ref="(\d+)"', row)
        return seen.get((tag, m.group(1))) if m else None

    rows = []
    for m in re.finditer(r"<row>(.*?)</row>", table_xml, re.S):
        row = m.group(1)
        start, dur, proc = value(row, "start-time"), value(row, "duration"), None
        pm = re.search(r'<process\s+id="(\d+)"[^>]*fmt="([^"]*)"', row)
        if pm:
            seen[("process", pm.group(1))] = pm.group(2)
            proc = pm.group(2)
        else:
            pr = re.search(r'<process\s+ref="(\d+)"', row)
            proc = seen.get(("process", pr.group(1))) if pr else None
        if start is None or dur is None or not start.isdigit() or not dur.isdigit():
            continue
        if process and not (proc and process in proc):
            continue
        rows.append((int(start) / 1e6, int(dur) / 1e6))
    rows.sort()
    return rows


def window(ops):
    marks = ops.get("marks", {})
    if "scroll-start" in marks and "scroll-end" in marks:
        return marks["scroll-start"], marks["scroll-end"]
    steps = ops.get("ops", [])
    if not steps:
        raise SystemExit("hitches: ops.json has no ops and no scroll marks")
    return steps[0]["t0_ms"], steps[-1]["t1_ms"]


def summarize(rows, epoch, win):
    lo, hi = win[0] - epoch, win[1] - epoch
    inside = [(s, d) for s, d in rows if lo <= s <= hi]
    events, last_end = 0, -1e9
    for start, dur in (r for r in inside if r[1] >= MIN_EVENT_MS):
        if start - last_end > MERGE_GAP_MS:
            events += 1
        last_end = max(last_end, start + dur)
    seconds = (hi - lo) / 1000
    total = sum(d for _, d in inside)
    return {
        "window_s": round(seconds, 3),
        "rows": len(inside),
        "hitch_ms": round(total, 3),
        "ratio": round(total / seconds, 4) if seconds > 0 else 0.0,
        "events": events,
        "durations": [round(d, 3) for _, d in inside],
    }


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--trace")
    p.add_argument("--info-xml")
    p.add_argument("--table-xml")
    p.add_argument("--table-out")
    p.add_argument("--process", help="count only the rows of the process whose name contains this")
    p.add_argument("--ops", required=True)
    p.add_argument("--out", required=True)
    a = p.parse_args()
    if a.trace:
        info, table = export(a.trace, "time-info"), export(a.trace, "hitches")
    elif a.info_xml and a.table_xml:
        info, table = open(a.info_xml).read(), open(a.table_xml).read()
    else:
        p.error("give --trace, or --info-xml with --table-xml")
    if a.table_out:
        open(a.table_out, "w").write(table)
    ops = json.load(open(a.ops))
    result = summarize(hitch_rows(table, a.process), epoch_ms(info), window(ops))
    json.dump(result, open(a.out, "w"))
    print(f"hitches: rows={result['rows']} events={result['events']} hitch_ms={result['hitch_ms']} "
          f"ratio={result['ratio']} window_s={result['window_s']}")


if __name__ == "__main__":
    sys.exit(main())
