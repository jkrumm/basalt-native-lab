#!/usr/bin/env bash
# kpi-build.sh <arm id> [--campaign C]: build-clean and build-incremental in seconds (PROTOCOL.md section 2), agent lane only.
# Clean: the arm's clean_dirs removed (warm package registry, sccache off), then its `build` command. Incremental: a warm
# debug build, the fixed edit (the Board column header string), the debug build again, the edit taken back.
# The arm file says what that means (spec/arm-toml.md, [kpi_build]); an arm without it is "not run".
# Runs in the Apple slot and only under a 1-minute load below 1 (KPI_LOAD_WAIT seconds, default 600); a snapshot tag waits
# 60 and then builds anyway.
# Exit: 0 ok, 1 a build failed, 2 usage, 3 not run.
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=lab-env.sh
source "$root/scripts/lab-env.sh"
# shellcheck source=kpi-lib.sh
source "$root/scripts/kpi-lib.sh"

arm="" campaign="" file=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --campaign) campaign="$2"; shift 2 ;;
    --file) file="$2"; shift 2 ;;
    -*) echo "usage: kpi-build.sh <arm> [--campaign C] [--file arm.toml]" >&2; exit 2 ;;
    *) arm="$1"; shift ;;
  esac
done
[[ -n "$arm" ]] || { echo "usage: kpi-build.sh <arm> [--campaign C]" >&2; exit 2; }
file="${file:-$("$root/scripts/arms.sh" file "$arm")}"

skip() {
  echo "kpi-build: not run: $1" >&2
  kpi_mark "$campaign" "$arm" build-clean "$1"
  kpi_mark "$campaign" "$arm" build-incremental "$1"
  exit 3
}

conf() { # <expression over the arm file d>
  python3 -I -c 'import sys,tomllib; d=tomllib.load(open(sys.argv[1],"rb")); k=d.get("kpi_build",{}); print(eval(sys.argv[2]))' "$file" "$1"
}
build="$(conf 'd.get("build","")')"
debug="$(conf 'k.get("debug_build","")')"
edit_file="$(conf 'k.get("edit_file","")')"
edit_from="$(conf 'k.get("edit_from","")')"
edit_to="$(conf 'k.get("edit_to","")')"
dirs="$(conf '"\n".join(k.get("clean_dirs",[]))')"
[[ -n "$build" && -n "$debug" && -n "$edit_file" && -n "$edit_from" && -n "$edit_to" && -n "$dirs" ]] ||
  skip "the arm file has no build command or no complete [kpi_build]"

# The measured builds run at the default priority (spec/arm-toml.md, [kpi_build]). A clamp, taskpolicy -b or -c
# background|utility|maintenance, in the command, in the recipe make runs for it, or in a script either names under
# scripts/, would make this arm's seconds another priority's: refuse the arm.
clamp='taskpolicy[[:space:]]+(-b|-c[[:space:]]+(background|utility|maintenance))([[:space:]]|$)'
clamp_in() { # <key> <command>
  local cmd="$2" made="" by="" s
  if [[ "$cmd" =~ (^|[[:space:]])make[[:space:]](.*)$ ]]; then
    local mk_args=()
    read -ra mk_args <<<"${BASH_REMATCH[2]}"
    made="$(make -n --no-print-directory -C "$root" "${mk_args[@]}" 2>/dev/null || true)"
  fi
  if grep -qE "$clamp" <<<"$cmd"; then
    by="the command"
  elif grep -qE "$clamp" <<<"$made"; then
    by="the recipe make runs for it"
  else
    while IFS= read -r s; do
      # A dry run shows the seed clone, a no-op here (LAB_SEED=0); its taskpolicy line is the seed's own background build.
      [[ "$s" != scripts/target-seed.sh ]] || continue
      if [[ -f "$root/$s" ]] && grep -qE "$clamp" "$root/$s"; then by="$s"; break; fi
    done < <(grep -oE 'scripts/[A-Za-z0-9_./-]+' <<<"$cmd"$'\n'"$made" || true)
  fi
  if [[ -n "$by" ]]; then
    echo "kpi-build: $arm: $1 is measured at the default priority, but $by clamps it with taskpolicy (spec/arm-toml.md, [kpi_build])" >&2
    exit 2
  fi
}
clamp_in build "$build"
clamp_in debug_build "$debug"
while IFS= read -r d; do
  [[ "$d" != /* && "/$d/" != */../* && "$d" != . ]] || { echo "kpi-build: clean_dirs stays inside the repo: $d" >&2; exit 2; }
done <<<"$dirs"
[[ -f "$root/$edit_file" ]] && grep -qF -- "$edit_from" "$root/$edit_file" || skip "the edit string is not in $edit_file"

# KPI_BUILD_CHECK=1 stops here: the arm can be built (scripts/kpi.test.sh).
[[ -z "${KPI_BUILD_CHECK:-}" ]] || exit 0

# Its own marker too: apple-slot sets LAB_APPLE_SLOT only where there is a factory.
[[ -n "${LAB_APPLE_SLOT:-}${KPI_BUILD_IN_SLOT:-}" ]] || KPI_BUILD_IN_SLOT=1 exec "$root/scripts/apple-slot" --alone "$0" "$arm" --file "$file" ${campaign:+--campaign "$campaign"}

load() { sysctl -n vm.loadavg | awk '{print $2}'; }
# A tag that is not campaign-<n> is a snapshot (campaign.sh): it builds under any load after a short wait, its env file
# holding the load, so that a rehearsal learns the builds run.
snapshot=0
[[ -z "$campaign" || "$campaign" =~ ^campaign-[0-9]+$ ]] || snapshot=1
wait_s=600
((!snapshot)) || wait_s=60
deadline=$((SECONDS + ${KPI_LOAD_WAIT:-$wait_s}))
until awk -v l="$(load)" 'BEGIN { exit !(l < 1) }'; do
  if ((SECONDS >= deadline)); then
    ((snapshot)) || skip "the host load stayed at 1 or more"
    echo "kpi-build: $arm: built under a load of $(load) (snapshot, not comparable)" >&2
    break
  fi
  sleep 10
done

# Every arm compiles cold and uncapped: no sccache, no cloned target seed, a cargo job per core.
export RUSTC_WRAPPER="" CARGO_BUILD_RUSTC_WRAPPER="" LAB_SCCACHE=0 LAB_SEED=0
ncpu="$(sysctl -n hw.ncpu)"
export CARGO_BUILD_JOBS="$ncpu" RUNE_JOBS="$ncpu"
unset CMAKE_BUILD_PARALLEL_LEVEL # the apple-slot that started this run capped it
export APPLE_JOBS=0 # build seconds are a lab figure: apple-slot's xcodebuild adds no -jobs (PROTOCOL.md section 2)
now() { python3 -I -c 'import time; print(time.monotonic())'; }
timed() { # <command>: seconds of one build, its output on stderr
  local t0 t1
  t0="$(now)"
  (cd "$root" && bash -c "$1") >&2 || { echo "kpi-build: failed: $1" >&2; exit 1; }
  t1="$(now)"
  awk -v a="$t0" -v b="$t1" 'BEGIN { printf "%.1f\n", b - a }'
}
result() { # <kpi> <seconds>
  echo "$1 $2 s"
  [[ -z "$campaign" ]] || kpi_record "$campaign" "$arm" "$1" s "$2" "[$2]"
}

while IFS= read -r d; do rm -rf "${root:?}/$d"; done <<<"$dirs"
seconds="$(timed "$build")"
result build-clean "$seconds"

timed "$debug" >/dev/null
backup="$(mktemp "${TMPDIR:-/tmp}/kpi-edit.XXXXXX")"
cp "$root/$edit_file" "$backup"
trap 'cp "$backup" "$root/$edit_file"; rm -f "$backup"' EXIT
trap 'exit 130' INT TERM
python3 -I -c 'import sys,pathlib; p=pathlib.Path(sys.argv[1]); p.write_text(p.read_text().replace(sys.argv[2], sys.argv[3], 1))' "$root/$edit_file" "$edit_from" "$edit_to"
seconds="$(timed "$debug")"
result build-incremental "$seconds"
