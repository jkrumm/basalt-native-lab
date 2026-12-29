#!/usr/bin/env python3
"""Draw the charts of report/paper.md. Standard library only.

    python3 report/figures/make.py

writes ratings.svg, stutter.svg, faults.svg and start-memory.svg beside this file. The same input gives the same bytes.
The fault chart reads report/faults.md. The other figures are typed here, since their raw files are not in the repo:
the ratings of 29 December 2026 and the MacBook run of 27 December 2026 (three rounds, tables in the paper's appendix).
"""

from html import escape
from pathlib import Path

HERE = Path(__file__).resolve().parent
FAULTS = HERE.parent / "faults.md"

INK, MUTED, GRID, PAPER, LIMIT, MARK = "#1f2328", "#59636e", "#d8dee4", "#ffffff", "#b42318", "#0b5cad"
FONT = "-apple-system, 'Segoe UI', Helvetica, Arial, sans-serif"

RATED = ["Rune", "Tauri wry", "wry, 120 Hz switch", "Tauri CEF", "SwiftUI", "Native Shell"]
RATINGS = [
    ("Scroll fast through all photos", [4, 5, 4, 5, 5, 5]),
    ("Open a photo, Escape at once", [5, 5, None, 5, 4, 4]),
    ("Zoom to 1:1, scrub the filmstrip", [5, 4, None, 4, 4, 5]),
    ("Drag a card, edit a title, undo", [3, 4, None, 4, 4, 4]),
    ("Open the palette, search, Escape", [5, 4, None, 4, 5, 5]),
    ("Select text in the long document", [5, 5, None, 5, 3, 4]),
    ("Make the window narrow", [4, 5, None, 5, 4, 4]),
    ("Switch scheme, contrast, accent", [5, 5, None, 5, 5, 5]),
]

ARMS = ["SwiftUI", "Rune", "Native Shell", "Tauri wry", "Tauri CEF"]
STUTTER = [[0.417, 4.583, 0.417], [1.25, 10.0, 10.0], [2.083, 0.417, 3.75], [47.912, 98.326, 124.157], [3.333, 7.916, 6.666]]
LONGEST = [[17, 92, 17], [17, 42, 25], [33, 17, 75], [33, 33, 33], [25, 75, 83]]
WARM = [[523.9, 474.3, 632.2], [301.0, 341.5, 367.2], [275.9, 349.9, 309.0], [656.2, 705.9, 735.1], [820.3, 850.3, 879.9]]
COLD = [[1668.8, 1836.6, 1833.5], [1586.9, 677.1, 667.4], [1250.8, 1598.4, 3566.4], [2084.4, 2223.1, 2264.0], [4719.0, 2517.5, 2523.1]]
IDLE = [[76.5, 74.1, 77.0], [113.4, 115.4, 113.1], [92.0, 87.1, 85.7], [160.4, 160.6, 160.6], [405.9, 400.8, 401.8]]
FULL = [[179.1, 156.3, 176.1], [346.4, 348.8, 354.8], [418.5, 427.8, 416.7], [399.9, 541.9, 397.2], [1011.9, 1074.4, 1009.9]]


def num(value):
    return f"{value:.1f}".rstrip("0").rstrip(".")


def text(x, y, words, size=13, fill=INK, anchor="start", weight="400"):
    return (
        f'<text x="{num(x)}" y="{num(y)}" font-size="{size}" fill="{fill}" text-anchor="{anchor}" '
        f'font-weight="{weight}">{escape(words)}</text>'
    )


def rect(x, y, w, h, fill, extra=""):
    return f'<rect x="{num(x)}" y="{num(y)}" width="{num(w)}" height="{num(h)}" fill="{fill}"{extra}/>'


def line(x1, y1, x2, y2, stroke=GRID, width=1, dash=""):
    dashes = f' stroke-dasharray="{dash}"' if dash else ""
    return (
        f'<line x1="{num(x1)}" y1="{num(y1)}" x2="{num(x2)}" y2="{num(y2)}" stroke="{stroke}" '
        f'stroke-width="{width}"{dashes}/>'
    )


def save(name, width, height, title, subtitle, desc, body):
    parts = [
        f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {width} {height}" width="{width}" height="{height}" '
        f'role="img" aria-labelledby="t d" font-family="{FONT}">',
        f'<title id="t">{escape(title)}</title>',
        f'<desc id="d">{escape(desc)}</desc>',
        rect(0.5, 0.5, width - 1, height - 1, PAPER, f' rx="8" stroke="{GRID}"'),
        text(24, 34, title, 18, weight="600"),
        text(24, 55, subtitle, 13, MUTED),
        *body,
        "</svg>",
    ]
    (HERE / name).write_text("\n".join(parts) + "\n", encoding="utf-8")


def ratings():
    fills = {3: ("#dbeafe", INK), 4: ("#7fb2e8", INK), 5: ("#0b5cad", "#ffffff")}
    left, top, cell, row = 252, 100, 98, 36
    body = []
    for column, name in enumerate(RATED):
        x = left + column * cell + cell / 2 - 2
        if name.startswith("wry,"):
            body += [text(x, top - 24, "wry with the", 12, MUTED, "middle"), text(x, top - 9, "120 Hz switch", 12, MUTED, "middle")]
        else:
            body.append(text(x, top - 9, name, 13, INK, "middle", "600"))
    for index, (step, values) in enumerate(RATINGS):
        y = top + index * row
        body.append(text(24, y + 21, step))
        for column, value in enumerate(values):
            x = left + column * cell
            if value is None:
                body.append(rect(x, y, cell - 4, row - 4, "none", f' rx="4" stroke="{GRID}"'))
                body.append(text(x + cell / 2 - 2, y + 21, "not rated", 11, MUTED, "middle"))
            else:
                fill, ink = fills[value]
                body.append(rect(x, y, cell - 4, row - 4, fill, ' rx="4"'))
                body.append(text(x + cell / 2 - 2, y + 22, str(value), 15, ink, "middle", "600"))
    save(
        "ratings.svg", 860, 408, "How the Mac apps felt",
        "1 is bad, 5 is great. One experienced user, one sitting, 29 December 2026, no blinding.",
        "Ratings of eight steps in five Mac apps, and of one step in a sixth build. All lie between 3 and 5.",
        body,
    )


def strip(x, y, width, title, rows, top_value, ticks, limit, limit_label, notes=None, names=True):
    """One dot per round, a bar at the middle value, a dashed line at the limit."""
    gutter = 104 if names else 0
    start, row = x + gutter, 32
    span = width - gutter

    def at(value):
        return start + value / top_value * span

    bottom = y + 26 + len(rows) * row
    body = [text(x, y - 12, title, 14, weight="600")] if title else []
    for tick in ticks:
        body.append(line(at(tick), y + 14, at(tick), bottom))
        body.append(text(at(tick), bottom + 17, f"{tick:,}", 12, MUTED, "middle"))
    body.append(line(at(limit), y + 8, at(limit), bottom, LIMIT, 2, "5 4"))
    body.append(text(at(limit) + 6, y + 10, limit_label, 12, LIMIT))
    for index, values in enumerate(rows):
        middle = y + 34 + index * row
        if names:
            body.append(text(x, middle + 4, ARMS[index]))
        median = sorted(values)[1]
        body.append(line(at(min(values)), middle, at(max(values)), middle, MARK, 2))
        body += [
            f'<circle cx="{num(at(value))}" cy="{num(middle)}" r="4.5" fill="{PAPER}" stroke="{MARK}" stroke-width="2"/>'
            for value in values
        ]
        body.append(rect(at(median) - 2, middle - 10, 4, 20, INK))
        if notes:
            body.append(text(notes[0], middle + 4, notes[1][index], 13, MUTED))
    return body


def stutter():
    notes = [" / ".join(str(gap) for gap in gaps) + " ms" for gaps in LONGEST]
    body = [text(680, 92, "Longest gap per round", 13, INK, weight="600")]
    body += strip(24, 82, 620, "", STUTTER, 130, [0, 25, 50, 75, 100, 125], 10, "limit 10", (680, notes))
    body.append(text(128, 306, "Milliseconds of late frames per second of scrolling", 12, MUTED))
    body.append(text(24, 332, "Tauri CEF: the planted stall that checks this figure was not seen there, so its reading is unproven.", 12, MUTED))
    save(
        "stutter.svg", 860, 350, "Stutter while scrolling 10,000 photos",
        "MacBook with a 120 Hz screen, 27 December 2026, three rounds of 20 s. Circle: a round. Bar: the middle one.",
        "Tauri wry reads 48, 98 and 124 ms per second, over the limit of 10, yet its longest gap is 33 ms. "
        "The other four read 10 or less, with longest gaps of up to 92 ms.",
        body,
    )


def fault_table():
    lines = FAULTS.read_text(encoding="utf-8").splitlines()
    head = lines.index("| Fault | Rune | SwiftUI | Tauri | Native Shell | Expo |", lines.index("## What noticed it first"))
    rows = []
    for entry in lines[head + 2:]:
        if not entry.startswith("| F"):
            break
        rows.append([cell.strip() for cell in entry.strip("|").split("|")])
    if len(rows) != 12:
        raise SystemExit(f"{FAULTS}: expected 12 faults, found {len(rows)}")
    return rows


def faults():
    kinds = {
        "compiler": ("#0b5cad", "#ffffff"), "lint": ("#0b5cad", "#ffffff"), "headless test": ("#7fb2e8", INK),
        "window test": ("#dbeafe", INK), "picture": ("#dbeafe", INK), "measurement": ("#dbeafe", INK),
        "nobody": ("#f6c3bd", INK),
    }
    left, top, cell, row = 320, 98, 104, 30
    body = [
        text(left + column * cell + cell / 2 - 2, top - 9, name, 13, INK, "middle", "600")
        for column, name in enumerate(["Rune", "SwiftUI", "Tauri wry", "Native Shell", "Expo"])
    ]
    for index, (fault, *cells) in enumerate(fault_table()):
        y = top + index * row
        body.append(text(24, y + 18, fault.split(" ", 1)[1].capitalize()))
        for column, words in enumerate(cells):
            fill, ink = kinds[words.rstrip("*† ")]
            x = left + column * cell
            body.append(rect(x, y, cell - 4, row - 4, fill, ' rx="4"'))
            body.append(text(x + cell / 2 - 2, y + 18, words.replace(" *", "*").replace(" †", "†"), 12, ink, "middle"))
    foot = top + 12 * row + 18
    body.append(text(24, foot, "* Expected from the code or a headless equivalent, not run for this fault.", 12, MUTED))
    body.append(text(24, foot + 18, "† Not planted: the Expo app already lost the focus by itself.", 12, MUTED))
    save(
        "faults.svg", 860, foot + 38, "Who notices a fault first",
        "The same twelve faults in five code bases, one run each, 26 and 27 December 2026. Red: nothing in the repo notices.",
        "A type error is caught by every compiler. A lost keyboard focus and a race between two edits are noticed by "
        "nothing in any stack, a full disk by nothing in the four Mac stacks.",
        body,
    )


def start_memory():
    body = strip(24, 102, 420, "Start with caches, ms", WARM, 1000, [0, 250, 500, 750, 1000], 400, "limit 400")
    body += strip(480, 102, 350, "First start, empty caches, ms", COLD, 5000, [0, 1000, 2000, 3000, 4000, 5000], 1000, "limit 1,000", names=False)
    body += strip(24, 354, 420, "Memory when idle, MiB", IDLE, 1200, [0, 300, 600, 900, 1200], 400, "limit 400")
    body += strip(480, 354, 350, "Memory after 10,000 photos, MiB", FULL, 1200, [0, 300, 600, 900, 1200], 1024, "1,024", names=False)
    save(
        "start-memory.svg", 860, 570, "Start time and memory",
        "MacBook with a 120 Hz screen, 27 December 2026, three rounds. Circle: a round. Bar: the middle one.",
        "Rune and Native Shell start inside the 400 ms limit. Only Rune comes under 1,000 ms on a first start, in two of "
        "three rounds. Tauri CEF uses about 400 MiB when idle, on the limit, and about 1,010 MiB after 10,000 photos.",
        body,
    )


if __name__ == "__main__":
    ratings()
    stutter()
    faults()
    start_memory()
