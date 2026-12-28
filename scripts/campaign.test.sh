#!/usr/bin/env bash
# Hermetic test of campaign.sh: a throwaway repo with its own origin, stand-in make, labdrive, apple-slot and sampler.
# Nothing is built. The stand-in labdrive keeps the refusals of the real one that the script meets; what the driver does
# inside a lane (extra rounds, ten rejects, a snapshot's runs) is tested in harness/labdrive.
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
tmp="$(mktemp -d "${TMPDIR:-/tmp}/campaign-test.XXXXXX")"
trap 'rm -rf "$tmp"' EXIT
fail() { cat "$tmp/out" >&2 || true; echo "campaign-test: $*" >&2; exit 1; }
export GIT_CONFIG_GLOBAL=/dev/null GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.com GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.com
unset GIT_DIR GIT_WORK_TREE CAMPAIGN_ROUNDS FACTORY_SLOT_RUN_MS

repo="$tmp/repo"
git init --quiet --bare "$tmp/origin.git"
git init --quiet -b master "$repo"
mkdir -p "$repo/scripts" "$repo/spec" "$repo/arms/tauri/cef" "$repo/arms/expo/lab" "$tmp/bin" "$tmp/home/bin"
cp "$root"/scripts/{campaign.sh,arms.sh,lab-env.sh,kpi-lib.sh} "$repo/scripts/"
cp -R "$root/spec/scenarios" "$repo/spec/"
arm() { # <dir> <id> <platform> [extra line]
  mkdir -p "$repo/arms/$1"
  printf 'id = "%s"\nplatform = "%s"\n%s\n' "$2" "$3" "${4:-}" >"$repo/arms/$1/${5:-arm.toml}"
}
arm tauri/cef tauri-cef macos 'pins = { tauri = "3.0.0-x", api = "1" }'
arm tauri/cef tauri-cef-hello macos 'hello_of = "tauri-cef"' arm-hello.toml
arm tauri/wry tauri-wry macos
arm swift swift-mac macos
arm rune rune-mac macos
arm expo expo-ios ios 'build = "echo built >>$MAKE_LOG"' arm-ios.toml
echo '{"dependencies":{"expo":"58.0.0"}}' >"$repo/arms/expo/lab/package.json"
printf '#!/bin/sh\n[ "$1" != --alone ] || shift\nSTAND_SLOT=1 "$@"\n' >"$repo/scripts/apple-slot"
chmod +x "$repo/scripts/apple-slot"
# The iPhone runner's walk: its a11y.json in --out.
mkdir -p "$repo/harness/ios-runner/Scripts"
printf '#!/bin/sh\nwhile [ "$1" != --out ]; do shift; done\nmkdir -p "$2" && echo "[]" >"$2/a11y.json"\n' >"$repo/harness/ios-runner/Scripts/run.sh"
chmod +x "$repo/harness/ios-runner/Scripts/run.sh"

# make: logs its arguments; the selftest prints what SELFTEST says; the cost steps write the files the real ones do; a
# Mac lane is the stand-in labdrive and the phone lane writes its lane file.
cat >"$tmp/bin/make" <<'SH'
#!/bin/sh
echo "$*${STAND_SLOT:+ in-apple-slot}${FACTORY_SLOT_RUN_MS:+ slot=$FACTORY_SLOT_RUN_MS}" >>"$MAKE_LOG"
[ "$1" != -C ] || shift 2
target="$1"
for a in "$@"; do case "$a" in *=*) eval "${a%%=*}=\"${a#*=}\"" ;; esac; done
[ -z "$MAKE_FAIL" ] || case "$*" in *"$MAKE_FAIL"*) exit 1 ;; esac
cell() { mkdir -p "$STAND_REPO/results/$CAMPAIGN/agent/$ARM" && echo '{}' >>"$STAND_REPO/results/$CAMPAIGN/agent/$ARM/$1.jsonl"; }
case "$target" in
  labdrive-selftest) echo "selftest: ${SELFTEST:-hitches=30 stalls=31} signposts=31" ;;
  kpi-size) cell bundle-size ;;
  kpi-loc) cell loc ;;
  arm-check) [ -z "${CAMPAIGN:-}" ] || cell testability ;;
  kpi-build) cell build-clean; cell build-incremental ;;
  measure)
    if [ "$LANE" = phone ]; then
      mkdir -p "$STAND_REPO/results/$CAMPAIGN/phone"
      echo "{\"status\":\"${PHONE:-ok}\",\"reason\":\"away\"}" >"$STAND_REPO/results/$CAMPAIGN/phone/lane.json"
    else
      "$BASALT_LAB_HOME/bin/labdrive" campaign --campaign "$CAMPAIGN"
    fi ;;
  report-data) echo '{"cells":[{"status":"pending"}]}' >"$STAND_REPO/results/$CAMPAIGN/summary.json" ;;
esac
SH
# labdrive: the stall control of the freeze, and a lane that refuses a cell another session wrote (exit 2), ends short of
# cells (SHORT, 4) or stops after ten rejected runs (STUCK, 1).
cat >"$tmp/home/bin/labdrive" <<'SH'
#!/bin/sh
[ "$1" = campaign ] || { echo "frames 100, hitches 40, stalls 40"; exit 0; }
while [ "$1" != --campaign ]; do shift; done
lane="$STAND_REPO/results/$2/agent"
for f in "$lane"/*/cold-start.jsonl* "$lane"/*/controls.jsonl*; do
  [ ! -e "$f" ] || { echo "labdrive: $f exists" >&2; exit 2; }
done
[ -z "${STUCK:-}" ] || { echo "labdrive: stopped after too many rejected runs in a row: gate load" >&2; exit 1; }
mkdir -p "$lane/swift-mac"
echo '{}' >"$lane/swift-mac/cold-start.jsonl"
[ -z "${SHORT:-}" ] || { echo "labdrive: short after the extra rounds: swift-mac tti: 17 of 18 runs" >&2; exit 4; }
SH
cat >"$tmp/bin/sampler" <<'SH'
#!/bin/sh
if [ "$1" = env ]; then
  while [ "$1" != --out ]; do shift; done
  echo '{"git_sha":"g","core_sha":"c","rune_rev":"r","dataset_hash":"d","toolchain":{"xcode":"X"}}' >"$2"
fi
SH
chmod +x "$tmp/bin/make" "$tmp/bin/sampler" "$tmp/home/bin/labdrive"

git -C "$repo" add -A
git -C "$repo" commit --quiet -m init
git -C "$repo" remote add origin "$tmp/origin.git"
git -C "$repo" push --quiet origin master

campaign() { # <args...>: lab-env.sh puts the toolchain first on PATH, so the stand-ins go in front after it
  : >"$tmp/make.log"
  BASALT_LAB_HOME="$tmp/home" MAKE_LOG="$tmp/make.log" MAKE_FAIL="${MAKE_FAIL:-}" STAND_REPO="$repo" SAMPLER="$tmp/bin/sampler" \
    LAB_ENV_FILE=/dev/null CAMPAIGN_GATE_WAIT=1 PATH="$tmp/bin:$PATH" bash "$repo/scripts/campaign.sh" "$@" >"$tmp/out" 2>&1
}
code() { local rc=0; campaign "$@" || rc=$?; echo "$rc"; }
logged() { grep -q -- "$1" "$tmp/make.log"; }
said() { grep -q -- "$1" "$tmp/out"; }
# lab-env.sh prepends to PATH; the stand-in make is defined after it.
printf 'export PATH="%s:$PATH"\n' "$tmp/bin" >>"$repo/scripts/lab-env.sh"
git -C "$repo" commit --quiet -am path
git -C "$repo" push --quiet origin master

[[ "$(code run campaign-1)" == 2 ]] || fail "the old verb did not exit 2"
said "prepare, mac, phone, builds and close" || fail "the old verb does not name the new ones"
[[ "$(code freeze nightly)" == 2 ]] || fail "a snapshot froze"

touch "$repo/untracked"
if campaign freeze campaign-1; then fail "a dirty tree froze"; fi
rm "$repo/untracked"
if SELFTEST="hitches=37 stalls=30" campaign freeze campaign-1; then fail "a selftest 23 % off froze"; fi
[[ -z "$(git -C "$repo" ls-remote --tags origin)" ]] || fail "a refused freeze pushed a tag"
# Untracked results (a snapshot's) do not stop a freeze.
mkdir -p "$repo/results/rehearsal" && touch "$repo/results/rehearsal/left"
campaign freeze campaign-1 || fail "freeze"
[[ "$(git -C "$repo" ls-remote --tags origin campaign-1 | wc -l | tr -d ' ')" == 1 ]] || fail "the tag is not on origin"
jq -e '.selftest == {hitches: 30, stalls: 31} and .stall_control.hitches == 40 and .tauri == "3.0.0-x" and .expo == "58.0.0"' \
  "$repo/results/campaign-1/freeze.json" >/dev/null || fail "freeze.json"
if campaign freeze campaign-1; then fail "a second freeze passed"; fi

agent="$repo/results/campaign-1/agent"
campaign prepare campaign-1 || fail "prepare"
for want in 'notarize TAG=campaign-1' 'deploy-kit CAMPAIGN=campaign-1' 'arm-release ARM=tauri-cef-hello' '^built$' \
  'kpi-size ARM=tauri-cef-hello' 'kpi-loc ARM=expo-ios' 'arm-check ARM=swift-mac' 'kpi-change ARM=swift-mac'; do
  logged "$want" || fail "prepare did not run: $want"
done
logged 'arm-check ARM=swift-mac CAMPAIGN=campaign-1 in-apple-slot' || fail "a Mac arm was checked outside the Apple slot"
if logged 'arm-check ARM=expo-ios CAMPAIGN=campaign-1 in-apple-slot'; then fail "an iPhone arm's check took the whole slot"; fi
if logged 'arm-check ARM=tauri-cef-hello'; then fail "a hello twin's testability was scored"; fi
if logged kpi-build || logged measure; then fail "prepare built for seconds or measured"; fi

# The cost KPIs are in the arm folders already: the lane starts, and may hold its slot longer than the project's 3 h.
campaign mac campaign-1 || fail "the agent lane after the cost KPIs"
# 4 full arms of 4500 s and a hello twin's 1700 s, plus half.
logged 'measure LANE=agent ARMS=all CAMPAIGN=campaign-1 slot=29550000' || fail "the lane's slot limit: $(grep measure "$tmp/make.log")"

# Short cells end the verb non-zero and named; a repeat moves the lane's files aside, keeps the cost KPIs and fills them.
if SHORT=1 campaign mac campaign-1; then fail "a short lane passed"; fi
said "17 of 18 runs" || fail "the short cell is not named"
said "left undone: measure agent" || fail "what was left undone is not named"
campaign mac campaign-1 || fail "a repeated lane"
[[ -f "$agent/swift-mac/cold-start.jsonl" && -f "$agent/swift-mac/bundle-size.jsonl" ]] || fail "a repeat lost the cost KPIs"
[[ "$(find "$tmp/home/superseded/campaign-1" -name cold-start.jsonl | wc -l | tr -d ' ')" == 2 ]] || fail "the earlier lanes are not kept"

if STUCK=1 campaign mac campaign-1; then fail "a stopped lane passed"; fi
said "rejected runs in a row: gate load" || fail "the gate is not named"
campaign mac campaign-1 || fail "the lane after a stopped one"

if campaign close campaign-1; then fail "a campaign without a phone lane and build times closed"; fi
said "no phone lane" || fail "the missing phone lane is not named"
if PHONE=pending campaign phone campaign-1; then fail "a phone away passed"; fi
said "phone lane pending: away" || fail "the pending phone is not named"
campaign phone campaign-1 || fail "the phone lane"
[[ -f "$repo/.campaign-hold" ]] || fail "a campaign left no hold against the pruner between its verbs"
[[ -f "$repo/results/campaign-1/phone/a11y/expo-ios.json" ]] || fail "the phone verb left no accessibility walk of an iPhone arm"
logged 'measure LANE=phone ARMS=all CAMPAIGN=campaign-1 slot=' || fail "the phone lane has no slot limit"
campaign builds campaign-1 || fail "builds"
logged 'kpi-build ARM=expo-ios' || fail "an iPhone arm's build was not timed"
logged 'arm-release ARM=tauri-cef-hello' || fail "the Mac apps were not built again after the cost KPIs"
if MAKE_FAIL="kpi-build ARM=rune-mac" campaign builds campaign-1; then fail "a failed build passed"; fi
logged 'kpi-build ARM=tauri-wry' || fail "a failed step stopped the verb"
campaign builds campaign-1 || fail "builds again"
[[ "$(wc -l <"$agent/swift-mac/build-clean.jsonl" | tr -d ' ')" == 1 ]] || fail "a repeat mixed two build sessions"
campaign close campaign-1 || fail "close"
[[ ! -e "$repo/.campaign-hold" ]] || fail "a closed campaign kept its hold on the checkout"
said "1 entries pending" || fail "pending cells are not named"
jq -e 'length == 1' "$repo/results/campaign-1/pending.json" >/dev/null || fail "pending.json"

# A snapshot needs no freeze, no tag and is not notarized.
campaign prepare rehearsal || fail "a snapshot's prepare"
if logged notarize; then fail "a snapshot was notarized"; fi
campaign mac rehearsal || fail "a snapshot's agent lane"
logged 'measure LANE=agent ARMS=all CAMPAIGN=rehearsal' || fail "a snapshot's lane did not run"

# The short finish: no driver proof on this host, and close takes the lanes that were not run, by name.
rm -f "$repo/.campaign-hold" # ignored in the real repo
if CAMPAIGN_SHORT=yes campaign freeze campaign-3; then fail "an unclear CAMPAIGN_SHORT froze"; fi
CAMPAIGN_SHORT=1 campaign freeze campaign-3 || fail "the short freeze"
if logged labdrive-selftest || logged ios-selftest || logged arm-release; then fail "the short freeze proved a driver"; fi
logged 'arm-check ARM=swift-mac' || fail "the short freeze did not check a Mac arm"
if logged 'arm-check ARM=expo-ios'; then fail "the short freeze checked an iPhone arm"; fi
[[ "$(git -C "$repo" ls-remote --tags origin campaign-3 | wc -l | tr -d ' ')" == 1 ]] || fail "the short tag is not on origin"
jq -e '.short and (.skipped | keys == ["ios_selftest", "selftest", "stall_control"]) and (has("selftest") | not)' \
  "$repo/results/campaign-3/freeze.json" >/dev/null || fail "the short freeze.json"
campaign prepare campaign-3 || fail "a short campaign's prepare"
campaign close campaign-3 || fail "a short campaign did not close"
jq -e 'any(.lane == "phone" and (.reason | startswith("not run: the short finish"))) and any(.kpi == "build-incremental")' \
  "$repo/results/campaign-3/pending.json" >/dev/null || fail "the lanes not run are not named"

# An official campaign measures its tag only.
if campaign mac campaign-2; then fail "a campaign without a tag ran"; fi
echo >>"$repo/scripts/kpi-lib.sh"
if campaign mac campaign-1; then fail "a changed tree was measured"; fi
echo "campaign-test: ok"
