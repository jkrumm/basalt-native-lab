#!/usr/bin/env python3
"""kpi-thinning.py <App Thinning Size Report.txt>: "<uncompressed MiB> <compressed MiB>" of the iPhone15,4 variant.

Xcode writes decimal units ("App size: 1.2 MB compressed, 3.4 MB uncompressed"). Exit 1 when the report has no such line.
"""
import re
import sys

UNITS = {"bytes": 1, "KB": 1000, "MB": 1000**2, "GB": 1000**3}


def sizes(report, device="iPhone15,4"):
    variants = [v for v in re.split(r"(?m)^Variant:", report)[1:] if device in v]
    for variant in variants:
        found = re.search(r"(?m)^App size: (.+?) compressed, (.+?) uncompressed", variant)
        if found:
            return mib(found[2]), mib(found[1])
    return None


def mib(text):
    if text == "Zero KB":
        return 0.0
    number, unit = text.split()
    # Xcode writes the user's locale: "8,9 MB" is 8.9, "1,049 KB" (three digits after the mark) is 1049.
    number = re.sub(r"[.,](?=\d{3}$)", "", number).replace(",", ".")
    return float(number) * UNITS[unit] / 1024**2


if __name__ == "__main__":
    with open(sys.argv[1], encoding="utf-8") as f:
        found = sizes(f.read())
    if not found:
        sys.exit("kpi-thinning: no 'App size' of an iPhone15,4 variant in the report")
    print(f"{found[0]:.2f} {found[1]:.2f}")
