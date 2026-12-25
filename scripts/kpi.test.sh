#!/usr/bin/env bash
# Hermetic tests of arm-check.sh and kpi-*.sh: a stand-in labdrive and sampler, nothing built. tokei is checked where it is.
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
tmp="$(mktemp -d "${TMPDIR:-/tmp}/kpi-test.XXXXXX")"
trap 'rm -rf "$tmp"' EXIT
fail() { echo "kpi-test: $*" >&2; exit 1; }
expect() { [[ "$1" == "$2" ]] || fail "$3: got '$1', want '$2'"; }

expect "$(grep -cE '^- [AM][0-9]+' "$root/spec/a11y.md")" 20 "items of spec/a11y.md"
expect "$(grep -cE '^- A[0-9]+' "$root/spec/a11y.md")" 12 "automatic items"

if command -v tokei >/dev/null 2>&1; then
  expect "$("$root/scripts/kpi-loc.sh" --spec "$root/scripts/fixtures/loc/loc.toml" 2>/dev/null)" 100 "loc of the fixture"
fi

printf '#!/bin/sh\nexit 3\n' >"$tmp/labdrive"
printf '#!/bin/sh\necho "$@" >>"%s"\n' "$tmp/sampler.log" >"$tmp/sampler"
chmod +x "$tmp/labdrive" "$tmp/sampler"
export LAB_LABDRIVE="$tmp/labdrive" SAMPLER="$tmp/sampler" LAB_RESULTS="$tmp/results"

out="$("$root/scripts/arm-check.sh" fixture --campaign t 2>/dev/null)"
expect "$(tail -n 1 <<<"$out")" "testability 0 of 5" "the fixture's score"
grep -q -- '--campaign t .*--kpi testability .*--status not run' "$tmp/sampler.log" || fail "scenarios that never ran were scored"

# Declared commands score when they do what they claim, and only then.
cat >"$tmp/arm.toml" <<'TOML'
id = "x"
[testability]
tree = "echo window"
a11y_json = "echo not-json"
screenshot = 'printf "\211PNG" > "$LAB_SHOT"'
input = "sleep 5"
TOML
mkdir -p "$tmp/repo/harness/labdrive/Fixtures/x" "$tmp/repo/scripts" "$tmp/repo/spec/scenarios"
cp "$root"/scripts/{arm-check.sh,arms.sh,lab-env.sh,kpi-lib.sh} "$tmp/repo/scripts/"
cp "$tmp/arm.toml" "$tmp/repo/harness/labdrive/Fixtures/x/arm.toml"
for n in 01 02 03 04 05 06 07 08 09 10 11 12; do : >"$tmp/repo/spec/scenarios/s$n-x.json"; done
printf '#!/bin/sh\nexit 0\n' >"$tmp/labdrive"
out="$(ARM_CHECK_TIMEOUT=1 "$tmp/repo/scripts/arm-check.sh" x --campaign scored 2>/dev/null)"
expect "$(tail -n 1 <<<"$out")" "testability 3 of 5" "tree, screenshot and scenarios"
grep -q -- '--campaign scored .*--value 3 --samples \[1,0,1,0,1\]' "$tmp/sampler.log" || fail "testability was not recorded"

printf 'id = "x"\n[testability]\nprepare = "false"\ntree = "touch ran-stale"\n' >"$tmp/repo/harness/labdrive/Fixtures/x/arm.toml"
"$tmp/repo/scripts/arm-check.sh" x --campaign unbuilt >/dev/null 2>&1
grep -q -- '--campaign unbuilt .*--status not run' "$tmp/sampler.log" || fail "an arm that could not be prepared was scored"
[[ ! -e "$tmp/repo/ran-stale" ]] || fail "a command ran after a failed prepare"
cp "$tmp/arm.toml" "$tmp/repo/harness/labdrive/Fixtures/x/arm.toml"

printf '#!/bin/sh\nexit 2\n' >"$tmp/labdrive"
"$tmp/repo/scripts/arm-check.sh" x --campaign refused >/dev/null 2>&1
grep -q -- '--campaign refused .*--status not run' "$tmp/sampler.log" || fail "a refused arm file was scored"

# A host that cannot run the scenarios marks the cell instead of scoring the arm.
printf '#!/bin/sh\necho "not run (session: the console is locked)"\nexit 3\n' >"$tmp/labdrive"
"$tmp/repo/scripts/arm-check.sh" x --campaign locked >/dev/null 2>&1
grep -q -- '--campaign locked .*--status not run' "$tmp/sampler.log" || fail "a locked console was scored"

mkdir -p "$tmp/Demo.app/Contents"
head -c 2097152 /dev/zero >"$tmp/Demo.app/Contents/blob"
if command -v ditto >/dev/null 2>&1; then
  "$root/scripts/kpi-size.sh" --app "$tmp/Demo.app" | grep -q '^bundle-size disk=2\.' || fail "size of a 2 MiB app"
fi

cat >"$tmp/thinning.txt" <<'TXT'
App Thinning Size Report for All Variants of X

Variant: X-1.ipa
Supported variant descriptors: [device: iPhone12,1, os-version: 26.0]
App size: 9 MB compressed, 9 MB uncompressed

Variant: X-2.ipa
Supported variant descriptors: [device: iPhone15,4, os-version: 26.0]
App + On Demand Resources size: 9 MB compressed, 9 MB uncompressed
App size: 1,049 KB compressed, 3.1 MB uncompressed
TXT
expect "$(python3 -I "$root/scripts/kpi-thinning.py" "$tmp/thinning.txt")" "2.96 1.00" "the thinned size of iPhone15,4"
sed -i.bak 's/1,049 KB compressed, 3.1 MB/8,9 MB compressed, 22,9 MB/' "$tmp/thinning.txt"
expect "$(python3 -I "$root/scripts/kpi-thinning.py" "$tmp/thinning.txt")" "21.84 8.49" "a decimal comma"

# The change record of an arm's directory, shared by both platforms and both Tauri runtimes; no record marks the cell.
mkdir -p "$tmp/change"
printf '{"arm":"tauri","files":8,"lines":131,"minutes":22.3}\n' >"$tmp/change/tauri.json"
expect "$(KPI_CHANGE_DIR="$tmp/change" "$root/scripts/kpi-change.sh" tauri-wry --campaign changed)" "8 131 22.3" "change cost of tauri-wry"
grep -q -- '--campaign changed .*--kpi change-cost .*--value 131 --samples \[8,131,22.3\]' "$tmp/sampler.log" || fail "change cost was not recorded"
KPI_CHANGE_DIR="$tmp/change" "$root/scripts/kpi-change.sh" rune-mac --campaign unchanged >/dev/null 2>&1
grep -q -- '--campaign unchanged .*--kpi change-cost .*--status not run' "$tmp/sampler.log" || fail "a missing change record was not marked"

printf 'id = "x"\n' >"$tmp/bare.toml"
rc=0
"$root/scripts/kpi-build.sh" x --file "$tmp/bare.toml" --campaign t >/dev/null 2>&1 || rc=$?
expect "$rc" 3 "an arm without [kpi_build]"
grep -q -- '--kpi build-clean .*--status not run' "$tmp/sampler.log" || fail "the build cell was not marked"

# The measured build runs at the default priority: a clamp in the build command, in the recipe make runs for it, or in a
# script it names refuses the arm (exit 2); a clean build is not refused.
prio="$tmp/prio"
mkdir -p "$prio/repo/scripts"
cp "$root"/scripts/{kpi-build.sh,kpi-lib.sh,lab-env.sh} "$prio/repo/scripts/"
printf 'a\n' >"$prio/repo/f.txt"
printf '.PHONY: clamped\nclamped:\n\ttaskpolicy -b true\n' >"$prio/repo/Makefile"
printf '#!/bin/sh\ntaskpolicy -c background true\n' >"$prio/repo/scripts/clamp.sh"
chmod +x "$prio/repo/scripts/clamp.sh"
clamp_case() { # <name> <build> [debug]: kpi-build's exit status for an arm whose builds are <build> and [debug]
  printf 'id = "x"\nbuild = "%s"\n[kpi_build]\ndebug_build = "%s"\nedit_file = "f.txt"\nedit_from = "a"\nedit_to = "b"\nclean_dirs = ["out"]\n' "$2" "${3:-true}" >"$prio/$1.toml"
  local rc=0
  LAB_APPLE_SLOT=1 KPI_LOAD_WAIT=0 "$prio/repo/scripts/kpi-build.sh" x --file "$prio/$1.toml" >"$prio/$1.out" 2>&1 || rc=$?
  echo "$rc"
}
expect "$(clamp_case flag 'taskpolicy -b true')" 2 "a taskpolicy -b build"
grep -q 'kpi-build: x: build is measured at the default priority' "$prio/flag.out" || fail "the refusal does not name the arm"
expect "$(clamp_case utility 'taskpolicy -c utility true')" 2 "a taskpolicy -c utility build"
expect "$(clamp_case script 'scripts/clamp.sh')" 2 "a clamp in a script the build runs"
grep -q 'scripts/clamp.sh clamps it' "$prio/script.out" || fail "the refusal does not name the script"
expect "$(clamp_case recipe 'make clamped')" 2 "a clamp in the recipe make runs"
expect "$(clamp_case debug 'true' 'taskpolicy -b true')" 2 "a clamp in debug_build"
grep -q 'kpi-build: x: debug_build is measured' "$prio/debug.out" || fail "the refusal does not name debug_build"
[[ "$(clamp_case clean 'true')" != 2 ]] || fail "a clean build was refused"
grep -q 'default priority' "$prio/clean.out" && fail "a clean build was named as clamped"

# Every arm gets as far as its first build: a complete [kpi_build], the edit string in place, no refused priority.
for arm in $("$root/scripts/arms.sh" ids); do
  KPI_BUILD_CHECK=1 "$root/scripts/kpi-build.sh" "$arm" >"$tmp/arm.log" 2>&1 || fail "kpi-build refuses $arm: $(cat "$tmp/arm.log")"
done

# hot_reload is what the sampler takes (hot_reload_cell in harness/sampler/src/summary.rs): "none" or seconds above 0. One
# other value in any arm file makes `make report-data` refuse the whole campaign.
bad_hot_reload() { # <arm file..>: the lines with another value
  grep -HnE '^hot_reload[[:space:]]*=' "$@" |
    grep -vE '=[[:space:]]*("none"|"?([1-9][0-9]*(\.[0-9]+)?|0\.[0-9]*[1-9][0-9]*)"?)[[:space:]]*(#.*)?$' || true
}
printf 'hot_reload = %s\n' '"none"' 1.4 '"0.8"' $'2\t# by hand' >"$tmp/hot-good.toml"
[[ -z "$(bad_hot_reload "$tmp/hot-good.toml")" ]] || fail "a valid hot_reload was refused: $(bad_hot_reload "$tmp/hot-good.toml")"
printf 'hot_reload = %s\n' '"nsh run"' 0 '""' '"-1"' >"$tmp/hot-bad.toml"
expect "$(bad_hot_reload "$tmp/hot-bad.toml" | wc -l | tr -d ' ')" 4 "hot_reload values the sampler refuses"
arm_files=()
while IFS= read -r f; do arm_files+=("$f"); done < <("$root/scripts/arms.sh" files)
[[ ${#arm_files[@]} -gt 0 ]] || fail "no arm file to check for hot_reload"
bad="$(bad_hot_reload "${arm_files[@]}")"
[[ -z "$bad" ]] || fail "hot_reload is \"none\" or seconds measured by hand (spec/arm-toml.md): $bad"

echo "kpi-test: ok"
