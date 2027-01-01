#!/usr/bin/env python3
"""LOC per arm and screen: tokei's code lines over the globs of spec/loc.toml (PROTOCOL.md section 2)."""
import argparse
import json
import re
import subprocess
import sys
import tomllib
from pathlib import Path

# Which sections of the spec make up an arm.
ARMS = {
    "rune-mac": ["rune"], "rune-ios": ["rune"], "swift-mac": ["swift-mac", "swift-shared"],
    "swift-ios": ["swift-ios", "swift-shared"], "tauri-cef": ["tauri"], "tauri-wry": ["tauri"], "expo-ios": ["expo"],
    "nsh-mac": ["nsh"], "nsh-ios": ["nsh"], "nitro-ios": ["nitro"],
    "exact-mac": ["exact"], "exact-ios": ["exact"],
}


def pattern(glob):
    """A glob relative to the root as a regex: ** crosses directories, * and ? do not."""
    parts = re.split(r"(\*\*/|\*\*|\*|\?)", glob)
    table = {"**/": "(?:.*/)?", "**": ".*", "*": "[^/]*", "?": "[^/]"}
    return re.compile("".join(table.get(p, re.escape(p)) for p in parts) + r"\Z")


def count(root, globs, excluded):
    """(code lines, globs that match no file)."""
    files, empty = set(), []
    for glob in globs:
        found = [f for f in root.glob(glob) if f.is_file()]
        if not found:
            empty.append(glob)
        files.update(f.relative_to(root).as_posix() for f in found)
    files = sorted(f for f in files if not any(e.match(f) for e in excluded))
    if not files:
        return 0, empty
    # tokei knows no Exact Contract, whose only comment is a line of //.
    contracts = [f for f in files if f.endswith(".contract")]
    lines = [line.strip() for f in contracts for line in (root / f).read_text().splitlines()]
    code = sum(1 for line in lines if line and not line.startswith("//"))
    if known := [f for f in files if f not in contracts]:
        out = subprocess.run(["tokei", "--output", "json", *known], cwd=root, check=True, capture_output=True, text=True).stdout
        code += sum(v["code"] for k, v in json.loads(out).items() if k != "Total")
    return code, empty


def main():
    ap = argparse.ArgumentParser(prog="kpi-loc")
    ap.add_argument("arm", nargs="?")
    ap.add_argument("--spec", required=True)
    ap.add_argument("--root", required=True)
    args = ap.parse_args()
    spec = tomllib.loads(Path(args.spec).read_text())
    excluded = [pattern(g) for g in spec.pop("exclude", [])]
    root = Path(args.root)

    if args.arm:
        # A hello twin is its arm's shell: the floor of the line count.
        hello = args.arm.endswith("-hello")
        sections = ARMS.get(args.arm.removesuffix("-hello"), [args.arm])
        if hello:
            spec = {name: {"shell": screens.get("shell", [])} for name, screens in spec.items()}
        if not any(s in spec for s in sections):
            sys.exit(f"kpi-loc: {args.spec} has no section for {args.arm}")
    else:
        sections = list(spec)
    total, per_screen = 0, []
    for section in sections:
        for screen, globs in spec.get(section, {}).items():
            lines, empty = count(root, globs, excluded)
            for glob in empty:
                print(f"kpi-loc: {section}.{screen}: nothing matches {glob}", file=sys.stderr)
            per_screen.append((section, screen, lines))
            total += lines

    if args.arm or len(sections) == 1:
        for section, screen, lines in per_screen:
            print(f"{section}.{screen} {lines}", file=sys.stderr)
        print(total)
    else:
        for section in sections:
            print(section, sum(n for s, _, n in per_screen if s == section))


main()
