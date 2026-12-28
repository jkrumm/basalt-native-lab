#!/usr/bin/env bash
# campaign.sh freeze|prepare|mac|phone|builds|close <tag> (make campaign STEP=<verb> TAG=<tag>): one campaign
# (docs/PROTOCOL.md section 3), split so that each part fits a window of its own and can be repeated alone.
#   freeze   refuses unless the tree is clean (untracked files under results/ aside) and at origin/master, every arm but
#            the hello twins passes arm-check and the drivers count their own stalls within 10 % on a quiet host (labdrive
#            selftest, the s04 stall control, ios-selftest); then writes results/<tag>/freeze.json, commits it, pushes
#            master and pushes the tag. Quiet window.
#            CAMPAIGN_SHORT=1 is the short finish (docs/PROTOCOL.md section 3): arm-check of the Mac arms only, no driver
#            proof on this host and no quiet window; freeze.json says so, and close expects no agent lane, phone lane or
#            build times and names them in pending.json.
#   prepare  notarize, deploy, verify, deploy-kit, the release build of every arm, kpi-size, kpi-loc, arm-check.
#   mac      the agent lane. Quiet window, hours.
#   phone    the phone lane, then the accessibility walk of every iPhone arm. Quiet window, hours.
#   builds   kpi-build of every arm, then the Mac apps again. A host with load under 1 (a snapshot builds under any).
#   close    report-data, pending.json, pack.
# From a verb on until close succeeds, .campaign-hold keeps prune-build off this checkout: a verb needs what earlier ones built.
# A failed step is named and the later ones still run; exit 1 when a step left something undone. A tag that is not
# campaign-<n> is a snapshot: no freeze, no notarization, and a run with failed gates is kept and marked. A repeated verb
# moves the files it writes again to BASALT_LAB_HOME/superseded/<tag>/ first: one cell never holds two sessions.
# CAMPAIGN_STALL_ARM (swift-mac) is the arm of the freeze's stall control, CAMPAIGN_GATE_WAIT (600) the seconds to wait
# for green gates, CAMPAIGN_ROUNDS the rounds of a lane.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$here/.." && pwd)"
# shellcheck source=lab-env.sh
source "$here/lab-env.sh"
# shellcheck source=kpi-lib.sh
source "$here/kpi-lib.sh"

die() { echo "campaign: $*" >&2; exit 1; }
say() { echo "campaign: $*"; }
usage() {
  echo "usage: campaign.sh freeze|prepare|mac|phone|builds|close <tag> (freeze takes campaign-<n>; another tag is a snapshot)" >&2
  exit 2
}

verb="${1:-}" tag="${2:-}"
[[ "$verb" != run ]] || echo "campaign: run is split into the verbs prepare, mac, phone, builds and close" >&2
case "$verb" in freeze | prepare | mac | phone | builds | close) ;; *) usage ;; esac
[[ "$tag" =~ ^[A-Za-z0-9_][A-Za-z0-9._-]*$ ]] || usage
official=0
[[ ! "$tag" =~ ^campaign-[0-9]+$ ]] || official=1
[[ "$verb" != freeze ]] || ((official)) || usage
cd "$root"
out="$root/results/$tag"
stall_arm="${CAMPAIGN_STALL_ARM:-swift-mac}"
work="$(mktemp -d "${TMPDIR:-/tmp}/lab-campaign.XXXXXX")"
trap 'rm -rf "$work"' EXIT

# Results that are not committed yet (another campaign's, a snapshot's) do not make the tree dirty.
clean() {
  local status
  status="$(git status --porcelain)" || die "git status failed"
  [[ -z "$(sed '/^?? results\//d' <<<"$status")" ]]
}

# The sampler's run gates, waited for: the build before a driver run has just loaded the host.
gates() {
  local deadline=$((SECONDS + ${CAMPAIGN_GATE_WAIT:-600}))
  until kpi_sampler gates --repo "$root"; do
    ((SECONDS < deadline)) || die "the host did not pass the run gates: a campaign needs the quiet window"
    sleep 30
  done
}

# within <hitches> <stalls>: PROTOCOL.md section 3, the instrument counts the stalls within 10 %.
# arm_check <arm> <make words...>: a Mac arm's scenarios drive the shared screen and arm-check takes no slot itself, so the
# whole check runs in the Apple slot (an iPhone arm's commands take it on their own).
arm_check() {
  local arm="$1" platform slot=()
  shift
  platform="$("$here/arms.sh" field "$arm" platform)" || return 1
  [[ "$platform" != macos ]] || slot=("$here/apple-slot")
  ${slot[@]+"${slot[@]}"} make arm-check ARM="$arm" "$@"
}

within() { awk -v h="$1" -v s="$2" 'BEGIN { d = h - s; if (d < 0) d = -d; exit !(s > 0 && d <= s * 0.1) }'; }

# counts <log>: "<hitches> <stalls>" of the last line that holds both ("hitches=N stalls=M" or "hitches N, stalls M").
counts() { sed -nE 's/.*hitches[= ]([0-9]+),? stalls[= ]([0-9]+).*/\1 \2/p' "$1" | tail -n 1; }

skip_reason="the short finish (docs/PROTOCOL.md section 3)"

# The drivers count their own stalls on a quiet host; sets hitches, stalls, st_h and st_s.
prove_drivers() {
  make arm-release ARM="$stall_arm"
  gates
  make labdrive-selftest LANE=agent 2>&1 | tee "$work/selftest.log" || die "labdrive selftest failed"
  read -r hitches stalls <<<"$(counts "$work/selftest.log")"
  within "${hitches:-0}" "${stalls:-0}" || die "selftest: hitches=${hitches:-none} stalls=${stalls:-none}, not within 10 %"

  gates
  "$here/apple-slot" --alone "${BASALT_LAB_HOME:-$HOME/BasaltLab}/bin/labdrive" run "$root/spec/scenarios/s04-fling.json" \
    --arm "$stall_arm" --lane agent --control stall --out "$work/stall" 2>&1 | tee "$work/stall.log" || die "the s04 stall control failed"
  read -r st_h st_s <<<"$(counts "$work/stall.log")"
  within "${st_h:-0}" "${st_s:-0}" || die "s04 stall control: hitches=${st_h:-none} stalls=${st_s:-none}, not within 10 %"

  gates
  make ios-selftest || die "ios-selftest failed (is the iPhone paired and awake?)"
}

freeze() {
  local short="${CAMPAIGN_SHORT:-0}"
  [[ "$short" == 0 || "$short" == 1 ]] || die "CAMPAIGN_SHORT is 0 or 1"
  clean || die "the tree is not clean"
  git fetch --quiet origin master --tags
  [[ "$(git rev-parse HEAD)" == "$(git rev-parse origin/master)" ]] || die "HEAD is not origin/master: push or rebase first"
  [[ -z "$(git ls-remote --tags origin "$tag")" ]] || die "$tag exists on origin"
  if git rev-parse --quiet --verify "refs/tags/$tag" >/dev/null; then die "$tag exists here"; fi

  local arm ids hitches stalls st_h st_s
  ids="$("$here/arms.sh" ids)" || die "arms.sh ids failed"
  if ((short)); then ids="$("$here/arms.sh" ids macos)" || die "arms.sh ids macos failed"; fi
  make labdrive
  for arm in $ids; do
    [[ "$arm" == *-hello ]] || arm_check "$arm" || die "arm-check of $arm failed"
  done
  ((short)) || prove_drivers

  mkdir -p "$out"
  clean || die "a check left the tree changed: $(git status --porcelain | head -n 5)"
  kpi_sampler env --repo "$root" --out "$work/env.json" >/dev/null
  local tauri expo
  tauri="$(sed -nE 's/^pins = .*[{ ]tauri = "([^"]+)".*/\1/p' "$("$here/arms.sh" file tauri-cef)")"
  expo="$(jq -r .dependencies.expo arms/expo/lab/package.json)"
  local proofs
  if ((short)); then
    proofs="$(jq -n --arg why "$skip_reason" '{short: true, skipped: {selftest: $why, stall_control: $why, ios_selftest: $why}}')"
  else
    proofs="$(jq -n --arg arm "$stall_arm" --argjson h "$hitches" --argjson s "$stalls" --argjson sh "$st_h" --argjson ss "$st_s" \
      '{selftest: {hitches: $h, stalls: $s}, stall_control: {arm: $arm, hitches: $sh, stalls: $ss}, ios_selftest: true}')"
  fi
  jq --arg tag "$tag" --arg tauri "$tauri" --arg expo "$expo" --argjson proofs "$proofs" \
    '{tag: $tag, head: .git_sha, core_sha, rune_rev, tauri: $tauri, expo: $expo, xcode: .toolchain.xcode, dataset_hash} + $proofs' \
    "$work/env.json" >"$out/freeze.json"
  git add "$out/freeze.json"
  git commit --quiet -m "chore(): freeze $tag"
  git push origin HEAD:master
  git tag "$tag"
  git push origin "$tag"
  say "$tag frozen at $(git rev-parse --short HEAD)"
}

failed=()
step() { # <name> <command...>
  say "step: $1"
  local name="$1"
  shift
  "$@" || { failed+=("$name"); say "step failed: $name"; }
}

# An official campaign measures its tag, whatever has been committed under results/ since.
require_tag() {
  ((official)) || return 0
  git rev-parse --quiet --verify "refs/tags/$tag" >/dev/null || die "no tag $tag: freeze first"
  git diff --quiet "$tag" -- . ':(exclude)results' || die "the tree differs from $tag outside results/"
}

# aside <path below results/<tag>...>: what an earlier run of this verb wrote there, kept outside the checkout.
stash="${BASALT_LAB_HOME:-$HOME/BasaltLab}/superseded/$tag/$(date -u +%Y%m%dT%H%M%SZ)-$$"
aside() {
  local rel moved=0
  for rel in "$@"; do
    [[ -e "$out/$rel" ]] || continue
    mkdir -p "$stash/$(dirname "$rel")"
    mv "$out/$rel" "$stash/$rel" || die "could not move $out/$rel aside"
    moved=1
  done
  ((!moved)) || say "moved what an earlier run wrote to $stash"
}

# cells <arm> <kpi...>: the files of those KPIs below results/<tag>, plain and packed.
cells() {
  local arm="$1" kpi
  shift
  for kpi in "$@"; do printf 'agent/%s/%s.jsonl\nagent/%s/%s.jsonl.gz\n' "$arm" "$kpi" "$arm" "$kpi"; done
}

aside_cells() { # <kpi...>: of every arm
  local arm file files=()
  for arm in $("$here/arms.sh" ids); do
    while IFS= read -r file; do files+=("$file"); done < <(cells "$arm" "$@")
  done
  aside "${files[@]}"
}

# What a lane may hold a test slot for, in ms: its computed length plus half, between 1 and 24 hours. A run costs its
# scenario's waits (a wheel's limit) plus <overhead> seconds of gates and launch; a hello twin plays its floor only.
slot_ms() { # <platform> <overhead s>
  local platform="$1" id file full=0 hello=0 seconds
  for id in $("$here/arms.sh" ids "$platform"); do
    file="$("$here/arms.sh" file "$id")" || die "no arm file of $id"
    if grep -q '^hello_of' "$file"; then hello=$((hello + 1)); else full=$((full + 1)); fi
  done
  seconds="$(jq -s -r --argjson o "$2" --argjson full "$full" --argjson hello "$hello" --argjson rounds "${CAMPAIGN_ROUNDS:-20}" '
    def lane: map(select(any(.steps[]; has("kpi"))) | ([.repeats // 1, $rounds] | min) * ($o + ([.steps[].seconds // 0] | add))) | add // 0;
    def named: .op == "goto" or ([.target, .from, .to, (.targets // [])[]] | any(type == "string"));
    def twin: .steps |= .[0:(map(named) | index(true))];
    ($full * lane + $hello * (map(twin) | lane)) * 1.5 | floor' "$root"/spec/scenarios/*.json)" || die "the lane's length could not be computed"
  ((seconds >= 3600)) || seconds=3600
  ((seconds <= 86400)) || seconds=86400
  echo $((seconds * 1000))
}

lane() { # <agent|phone> <platform> <overhead s>
  local ms
  ms="$(slot_ms "$2" "$3")" || exit 1
  say "the $1 lane may hold its slot for $((ms / 60000)) minutes"
  step "measure $1" env FACTORY_SLOT_RUN_MS="$ms" make measure LANE="$1" ARMS=all CAMPAIGN="$tag" ${CAMPAIGN_ROUNDS:+ROUNDS="$CAMPAIGN_ROUNDS"}
}

mac_apps() { # <name of the step>: a clean build removes the build folder an arm shares with its twins and platforms
  local arm
  for arm in $("$here/arms.sh" macos); do
    step "$1 $arm" make arm-release ARM="$arm"
  done
}

prepare() {
  local main arm ids cmd
  ids="$("$here/arms.sh" ids)" || die "arms.sh ids failed"
  main="$(dirname "$(git rev-parse --path-format=absolute --git-common-dir)")"
  if ((official)); then
    git -C "$main" diff --quiet "$tag" -- . ':(exclude)results' || die "the main checkout differs from $tag: deploy builds from it"
    step notarize make notarize TAG="$tag"
  fi
  step deploy make -C "$main" deploy
  step verify make verify
  step deploy-kit make deploy-kit CAMPAIGN="$tag"
  mac_apps build
  for arm in $("$here/arms.sh" ios); do
    cmd="$("$here/arms.sh" field "$arm" build)"
    if [[ -n "$cmd" ]]; then step "build $arm" bash -c "$cmd"; else failed+=("build $arm: its arm file has no build"); fi
  done
  aside_cells bundle-size loc testability change-cost
  for arm in $ids; do
    step "kpi-size $arm" make kpi-size ARM="$arm" CAMPAIGN="$tag"
    step "kpi-loc $arm" make kpi-loc ARM="$arm" CAMPAIGN="$tag"
    [[ "$arm" == *-hello ]] || step "arm-check $arm" arm_check "$arm" CAMPAIGN="$tag"
    [[ "$arm" == *-hello ]] || step "kpi-change $arm" make kpi-change ARM="$arm" CAMPAIGN="$tag"
  done
}

mac() {
  # The lane's own files: the cost steps write beside them.
  aside_cells cold-start warm-start tti idle-cpu idle-mem mem-10k mem-retained scroll-p95 hitch-ratio key-to-screen controls
  lane agent macos 30
}

phone() {
  aside phone frames/phone
  lane phone ios 60
  # A phone away ends the runner with 0: its lane file says what it left.
  local state
  state="$(jq -r 'if .status == "ok" then "ok" else "\(.status): \(.reason)" end' "$out/phone/lane.json")" || state="no readable lane file"
  [[ "$state" == ok ]] || { failed+=("phone lane $state"); return; }
  local arm ids
  ids="$("$here/arms.sh" ids ios)" || die "arms.sh ids ios failed"
  for arm in $ids; do
    [[ "$arm" == *-hello ]] || step "a11y $arm" phone_a11y "$arm"
  done
}

# The automatic accessibility items of an iPhone arm (spec/a11y.md), where report-data reads them.
phone_a11y() { # <arm>
  local file bundle
  file="$("$here/arms.sh" file "$1")" && bundle="$("$here/arms.sh" field "$1" bundle_id)" || return 1
  "$here/apple-slot" harness/ios-runner/Scripts/run.sh a11y --bundle "$bundle" --arm "$file" --out "$work/a11y-$1" || return 1
  mkdir -p "$out/phone/a11y" && cp "$work/a11y-$1/a11y.json" "$out/phone/a11y/$1.json"
}

builds() {
  local arm ids
  ids="$("$here/arms.sh" ids)" || die "arms.sh ids failed"
  aside_cells build-clean build-incremental
  for arm in $ids; do
    step "kpi-build $arm" make kpi-build ARM="$arm" CAMPAIGN="$tag"
  done
  mac_apps rebuild
}

close() {
  [[ -d "$out" ]] || die "no results/$tag: nothing to close"
  local short=false
  if [[ -f "$out/freeze.json" ]]; then short="$(jq -r '.short // false' "$out/freeze.json")" || die "freeze.json cannot be read"; fi
  local skipped='[]'
  if [[ "$short" == true ]]; then
    skipped="$(jq -n --arg why "not run: $skip_reason" '[{lane: "agent", kpi: "every runtime KPI"}, {lane: "phone", kpi: "every runtime KPI"},
      {lane: "agent", kpi: "build-clean"}, {lane: "agent", kpi: "build-incremental"}] | map(. + {arm: "every arm", reason: $why})')"
  else
    compgen -G "$out/agent/*/cold-start.jsonl*" >/dev/null || failed+=("no agent lane: campaign mac")
    [[ -f "$out/phone/lane.json" ]] || failed+=("no phone lane: campaign phone")
    compgen -G "$out/agent/*/build-clean.jsonl*" >/dev/null || failed+=("no build times: campaign builds")
  fi
  step report-data make report-data CAMPAIGN="$tag"
  if [[ -f "$out/summary.json" ]]; then
    jq --argjson skipped "$skipped" '$skipped + [.cells[] | select(.status == "pending") | {lane, arm, kpi, reason}]' "$out/summary.json" >"$out/pending.json"
    say "$(jq length "$out/pending.json") entries pending or not run (results/$tag/pending.json)"
  fi
  step pack kpi_sampler pack --campaign "$tag" --results "$root/results"
}

if [[ "$verb" == freeze ]]; then
  freeze
  exit 0
fi
require_tag
# Between verbs nothing runs here, and prune-build would take the apps prepare built: hold the checkout until close.
hold="$root/.campaign-hold"
touch "$hold"
"$verb"
[[ "$verb" != close ]] || ((${#failed[@]} > 0)) || rm -f "$hold"
if ((${#failed[@]} > 0)); then
  printf 'campaign: left undone: %s\n' "${failed[@]}" >&2
  die "$tag $verb is not complete: repeat it, or go on with what it has"
fi
say "$tag $verb done"
