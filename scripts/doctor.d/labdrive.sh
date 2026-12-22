#!/usr/bin/env bash
# Doctor report for the Mac driver: is it installed, and does it hold its grants. Never fails the doctor.
drive="${BASALT_LAB_HOME:-$HOME/BasaltLab}/bin/labdrive"
if [ ! -x "$drive" ]; then echo "labdrive: not installed (make labdrive)"; exit 0; fi
echo "labdrive: $("$drive" grants 2>&1 | head -1)"
echo "labdrive: console $("$drive" preflight 2>&1 | head -1)"
exit 0
