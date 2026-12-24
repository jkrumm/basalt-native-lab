#!/usr/bin/env bash
# Hermetic test of campaign.sh: a throwaway repo with its own origin, stand-in make, apple-slot and sampler. Nothing built.
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
tmp="$(mktemp -d "${TMPDIR:-/tmp}/campaign-test.XXXXXX")"
trap 'rm -rf "$tmp"' EXIT
fail() { echo "campaign-test: $*" >&2; exit 1; }
export GIT_CONFIG_GLOBAL=/dev/null GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.com GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.com
unset GIT_DIR GIT_WORK_TREE

repo="$tmp/repo"
git init --quiet --bare "$tmp/origin.git"
git init --quiet -b master "$repo"
mkdir -p "$repo/scripts" "$repo/arms/tauri/cef" "$repo/arms/expo/lab" "$tmp/bin"
cp "$root"/scripts/{campaign.sh,arms.sh,lab-env.sh,kpi-lib.sh} "$repo/scripts/"
printf 'id = "tauri-cef"\nplatform = "macos"\npins = { tauri = "3.0.0-x", api = "1" }\n' >"$repo/arms/tauri/cef/arm.toml"
echo '{"dependencies":{"expo":"58.0.0"}}' >"$repo/arms/expo/lab/package.json"
printf '#!/bin/sh\n"$@"\n' >"$repo/scripts/apple-slot"
chmod +x "$repo/scripts/apple-slot"

# make: logs its arguments; the selftest prints what SELFTEST says.
cat >"$tmp/bin/make" <<'SH'
#!/bin/sh
echo "$*" >>"$MAKE_LOG"
case "$*" in
  labdrive-selftest*) echo "selftest: ${SELFTEST:-hitches=30 stalls=31} signposts=31" ;;
  *"$MAKE_FAIL"*) [ -z "$MAKE_FAIL" ] || exit 1 ;;
esac
SH
mkdir -p "$tmp/home/bin"
printf '#!/bin/sh\necho "frames 100, hitches 40, stalls 40"\n' >"$tmp/home/bin/labdrive"
cat >"$tmp/bin/sampler" <<'SH'
#!/bin/sh
if [ "$1" = env ]; then
  while [ "$1" != --out ]; do shift; done
  echo '{"git_sha":"g","core_sha":"c","rune_rev":"r","dataset_hash":"d","toolchain":{"xcode":"X"}}' >"$2"
fi
SH
chmod +x "$tmp/bin/make" "$tmp/bin/sampler" "$tmp/home/bin/labdrive"

printf 'id = "tauri-cef-hello"\nplatform = "macos"\n' >"$repo/arms/tauri/cef/arm-hello.toml"
git -C "$repo" add -A
git -C "$repo" commit --quiet -m init
git -C "$repo" remote add origin "$tmp/origin.git"
git -C "$repo" push --quiet origin master

campaign() { # <args...>: lab-env.sh puts the toolchain first on PATH, so the stand-ins go in front after it
  BASALT_LAB_HOME="$tmp/home" MAKE_LOG="$tmp/make.log" MAKE_FAIL="${MAKE_FAIL:-}" SAMPLER="$tmp/bin/sampler" \
    LAB_ENV_FILE=/dev/null CAMPAIGN_GATE_WAIT=1 PATH="$tmp/bin:$PATH" bash "$repo/scripts/campaign.sh" "$@" >"$tmp/out" 2>&1
}
# lab-env.sh prepends to PATH; the stand-in make is defined after it.
printf 'export PATH="%s:$PATH"\n' "$tmp/bin" >>"$repo/scripts/lab-env.sh"
git -C "$repo" commit --quiet -am path
git -C "$repo" push --quiet origin master

if campaign freeze nightly; then fail "a tag that is not campaign-<n> passed"; fi
touch "$repo/untracked"
if campaign freeze campaign-1; then fail "a dirty tree froze"; fi
rm "$repo/untracked"
if SELFTEST="hitches=37 stalls=30" campaign freeze campaign-1; then fail "a selftest 23 % off froze"; fi
[[ -z "$(git -C "$repo" ls-remote --tags origin)" ]] || fail "a refused freeze pushed a tag"
rm -rf "$repo/results"

campaign freeze campaign-1 || { cat "$tmp/out" >&2; fail "freeze"; }
[[ "$(git -C "$repo" ls-remote --tags origin campaign-1 | wc -l | tr -d ' ')" == 1 ]] || fail "the tag is not on origin"
jq -e '.selftest == {hitches: 30, stalls: 31} and .stall_control.hitches == 40 and .tauri == "3.0.0-x" and .expo == "58.0.0"' \
  "$repo/results/campaign-1/freeze.json" >/dev/null || fail "freeze.json"
if campaign freeze campaign-1; then fail "a second freeze passed"; fi

if MAKE_FAIL="LANE=agent" campaign run campaign-1; then fail "a failed lane passed"; fi
grep -q 'LANE=phone' "$tmp/make.log" || fail "a failed step stopped the run"
grep -q 'kpi-size ARM=tauri-cef-hello' "$tmp/make.log" || fail "the hello twin's size was not recorded"
if grep -q 'arm-check ARM=tauri-cef-hello' "$tmp/make.log"; then fail "a hello twin's testability was scored"; fi
grep -q 'arm-release ARM=tauri-cef-hello' "$tmp/make.log" || fail "the Mac apps were not built again after the cost KPIs"
grep -q 'measure agent' "$tmp/out" || fail "the failed step is not named"
echo "campaign-test: ok"
