#!/usr/bin/env bash
# arm-check.sh <arm id> [--campaign C]: testability 0 to 5 (PROTOCOL.md section 2), a point each:
#   tree        [testability] command: element tree dump without a display (exit 0, output)
#   a11y_json   [testability] command: the accessibility tree as JSON (exit 0, parses)
#   screenshot  [testability] command: writes a PNG to $LAB_SHOT without a GUI session
#   input       [testability] command: scripted input with an idle wait (exit 0)
#   scenarios   s01 to s12 pass under labdrive on the agent lane
# A command the arm file does not declare scores 0. Each command has 60 s (ARM_CHECK_TIMEOUT). [testability] prepare builds
# what the commands run, before them and without the limit; when it fails nothing was tried and the cell is not run. An
# iPhone arm has no agent lane, so its scenarios point is 0.
# The id may also be a harness fixture's (harness/labdrive/Fixtures/*/arm.toml). Exit 0 whatever the score, 2 usage.
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=lab-env.sh
source "$root/scripts/lab-env.sh"
# shellcheck source=kpi-lib.sh
source "$root/scripts/kpi-lib.sh"

arm="" campaign=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --campaign) campaign="$2"; shift 2 ;;
    -*) echo "usage: arm-check.sh <arm> [--campaign C]" >&2; exit 2 ;;
    *) arm="$1"; shift ;;
  esac
done
[[ -n "$arm" ]] || { echo "usage: arm-check.sh <arm> [--campaign C]" >&2; exit 2; }

file="$("$root/scripts/arms.sh" file "$arm" 2>/dev/null || true)"
if [[ -z "$file" ]]; then
  file="$(grep -lx "id = \"$arm\"" "$root"/harness/labdrive/Fixtures/*/arm.toml | head -n 1 || true)"
  [[ -n "$file" ]] || { echo "arm-check: no arm or fixture with id $arm" >&2; exit 2; }
fi

tmp="$(mktemp -d "${TMPDIR:-/tmp}/arm-check.XXXXXX")"
trap 'rm -rf "$tmp"' EXIT

command_of() { # <name>
  python3 -I -c 'import sys,tomllib; print(tomllib.load(open(sys.argv[1],"rb")).get("testability",{}).get(sys.argv[2],""))' "$file" "$1"
}

# Runs a command from the repo root with a deadline that takes its whole process group; stdout into $tmp/out.
timed() { # <command>
  (cd "$root" && LAB_SHOT="$tmp/shot.png" python3 -I -c '
import os, signal, subprocess, sys
p = subprocess.Popen(["bash", "-c", sys.argv[1]], stdout=open(sys.argv[2], "wb"), start_new_session=True)
try:
    sys.exit(p.wait(timeout=float(sys.argv[3])))
except subprocess.TimeoutExpired:
    os.killpg(p.pid, signal.SIGKILL)
    sys.exit(124)
' "$1" "$tmp/out" "${ARM_CHECK_TIMEOUT:-60}")
}

proves() { # <name>
  case "$1" in
    tree) [[ -s "$tmp/out" ]] ;;
    a11y_json) python3 -I -c 'import json,sys; sys.exit(not json.load(open(sys.argv[1])))' "$tmp/out" 2>/dev/null ;;
    screenshot) [[ -f "$tmp/shot.png" && "$(head -c 4 "$tmp/shot.png" | tail -c 3)" == PNG ]] ;;
    input) true ;;
  esac
}

score=0 marks=() unmeasured=""
prepare="$(command_of prepare)"
if [[ -n "$prepare" ]] && ! (cd "$root" && bash -c "$prepare") >&2; then
  unmeasured="the prepare command failed"
fi
point() { # <name> <1|0> <why>
  echo "$1 $2 $3"
  marks+=("$2")
  score=$((score + $2))
}

for name in tree a11y_json screenshot input; do
  cmd="$(command_of "$name")"
  if [[ -n "$unmeasured" ]]; then
    point "$name" 0 "$unmeasured"
    continue
  fi
  if [[ -z "$cmd" ]]; then
    point "$name" 0 "not declared"
    continue
  fi
  rm -f "$tmp/shot.png"
  rc=0
  timed "$cmd" >&2 || rc=$?
  if ((rc == 0)) && proves "$name"; then point "$name" 1 ok; else point "$name" 0 "failed (exit $rc)"; fi
done

labdrive="${LAB_LABDRIVE:-${BASALT_LAB_HOME:-$HOME/BasaltLab}/bin/labdrive}"
scenarios=("$root"/spec/scenarios/s*.json)
why="ok"
((${#scenarios[@]} == 12)) || why="spec/scenarios holds ${#scenarios[@]} scenarios, not 12"
if [[ "$(python3 -I -c 'import sys,tomllib; print(tomllib.load(open(sys.argv[1],"rb")).get("platform",""))' "$file")" == ios ]]; then
  why="an iPhone arm has no agent lane"
fi
[[ -z "$unmeasured" ]] || why="$unmeasured"
if [[ "$why" == ok ]]; then
  # Here, not in each run's captured log.
  if [[ -z "${LAB_LABDRIVE:-}" ]]; then
    "$root/scripts/labdrive-stamp.sh" check
    export LAB_DRIVER_CHECKED=1
  fi
  for s in "${scenarios[@]}"; do
    rc=0
    "$labdrive" run "$s" --arm "$file" --lane agent --out "$tmp/runs" --root "$root" >"$tmp/run.log" 2>&1 || rc=$?
    cat "$tmp/run.log" >&2
    ((rc == 0)) && continue
    why="$(basename "$s" .json) did not pass"
    # Only exit 1 (the run failed) is a verdict on the arm. Any other exit (not run, a refused file, no driver) tried nothing.
    if ((rc != 1)); then
      unmeasured="the scenarios could not run on this host: $(grep -m1 '^not run' "$tmp/run.log" || echo "labdrive exit $rc")"
      why="$unmeasured"
    fi
    break
  done
fi
if [[ "$why" == ok ]]; then point scenarios 1 ok; else point scenarios 0 "$why"; fi

echo "testability $score of 5"
if [[ -n "$campaign" ]]; then
  if [[ -n "$unmeasured" ]]; then
    kpi_mark "$campaign" "$arm" testability "$unmeasured"
  else
    samples="$(IFS=,; printf '[%s]' "${marks[*]}")"
    kpi_record "$campaign" "$arm" testability points "$score" "$samples"
  fi
fi
