#!/usr/bin/env bash
# campaign.sh freeze|run <campaign-n> (make campaign STEP=freeze|run TAG=campaign-<n>): one official campaign (docs/PROTOCOL.md section 3).
#   freeze  refuses unless the tree is clean and at origin/master, every arm but the hello twins passes arm-check and the drivers count their own
#           stalls within 10 % on a quiet host (labdrive selftest, the s04 stall control, ios-selftest); then writes
#           results/<tag>/freeze.json, commits it, pushes master and pushes the tag
#   run     from the tag: notarize, deploy, verify, the cost KPIs per arm, the agent and phone lanes, report-data, pack.
#           A failed step is named and the later ones still run; exit 1 when any step failed.
# Both need the quiet window: every driver run is behind the sampler's gates. CAMPAIGN_STALL_ARM (swift-mac) is the arm of the
# freeze's stall control, CAMPAIGN_GATE_WAIT (600) the seconds to wait for green gates, CAMPAIGN_ROUNDS the rounds of a lane.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$here/.." && pwd)"
# shellcheck source=lab-env.sh
source "$here/lab-env.sh"
# shellcheck source=kpi-lib.sh
source "$here/kpi-lib.sh"

die() { echo "campaign: $*" >&2; exit 1; }
say() { echo "campaign: $*"; }

verb="${1:-}" tag="${2:-}"
[[ ( "$verb" == freeze || "$verb" == run ) && "$tag" =~ ^campaign-[0-9]+$ ]] || { echo "usage: campaign.sh freeze|run campaign-<n>" >&2; exit 2; }
cd "$root"
out="$root/results/$tag"
stall_arm="${CAMPAIGN_STALL_ARM:-swift-mac}"
work="$(mktemp -d "${TMPDIR:-/tmp}/lab-campaign.XXXXXX")"
trap 'rm -rf "$work"' EXIT

clean() { [[ -z "$(git status --porcelain)" ]]; }

# The sampler's run gates, waited for: the build before a driver run has just loaded the host.
gates() {
  local deadline=$((SECONDS + ${CAMPAIGN_GATE_WAIT:-600}))
  until kpi_sampler gates --repo "$root"; do
    ((SECONDS < deadline)) || die "the host did not pass the run gates: a campaign needs the quiet window"
    sleep 30
  done
}

# within <hitches> <stalls>: PROTOCOL.md section 3, the instrument counts the stalls within 10 %.
within() { awk -v h="$1" -v s="$2" 'BEGIN { d = h - s; if (d < 0) d = -d; exit !(s > 0 && d <= s * 0.1) }'; }

# counts <log>: "<hitches> <stalls>" of the last line that holds both ("hitches=N stalls=M" or "hitches N, stalls M").
counts() { sed -nE 's/.*hitches[= ]([0-9]+),? stalls[= ]([0-9]+).*/\1 \2/p' "$1" | tail -n 1; }

freeze() {
  clean || die "the tree is not clean"
  git fetch --quiet origin master --tags
  [[ "$(git rev-parse HEAD)" == "$(git rev-parse origin/master)" ]] || die "HEAD is not origin/master: push or rebase first"
  [[ -z "$(git ls-remote --tags origin "$tag")" ]] || die "$tag exists on origin"
  if git rev-parse --quiet --verify "refs/tags/$tag" >/dev/null; then die "$tag exists here"; fi

  local arm ids hitches stalls st_h st_s
  ids="$("$here/arms.sh" ids)" || die "arms.sh ids failed"
  for arm in $ids; do
    [[ "$arm" == *-hello ]] || make arm-check ARM="$arm" || die "arm-check of $arm failed"
  done
  make labdrive
  make arm-release ARM="$stall_arm"

  gates
  make labdrive-selftest LANE=agent 2>&1 | tee "$work/selftest.log" || die "labdrive selftest failed"
  read -r hitches stalls <<<"$(counts "$work/selftest.log")"
  within "${hitches:-0}" "${stalls:-0}" || die "selftest: hitches=${hitches:-none} stalls=${stalls:-none}, not within 10 %"

  gates
  "$here/apple-slot" "${BASALT_LAB_HOME:-$HOME/BasaltLab}/bin/labdrive" run "$root/spec/scenarios/s04-fling.json" \
    --arm "$stall_arm" --lane agent --control stall --out "$work/stall" 2>&1 | tee "$work/stall.log" || die "the s04 stall control failed"
  read -r st_h st_s <<<"$(counts "$work/stall.log")"
  within "${st_h:-0}" "${st_s:-0}" || die "s04 stall control: hitches=${st_h:-none} stalls=${st_s:-none}, not within 10 %"

  gates
  make ios-selftest || die "ios-selftest failed (is the iPhone paired and awake?)"

  mkdir -p "$out"
  clean || die "a check left the tree changed: $(git status --porcelain | head -n 5)"
  kpi_sampler env --repo "$root" --out "$work/env.json" >/dev/null
  local tauri expo
  tauri="$(sed -nE 's/^pins = .*[{ ]tauri = "([^"]+)".*/\1/p' "$("$here/arms.sh" file tauri-cef)")"
  expo="$(jq -r .dependencies.expo arms/expo/lab/package.json)"
  jq --arg tag "$tag" --arg tauri "$tauri" --arg expo "$expo" --arg arm "$stall_arm" \
    --argjson h "$hitches" --argjson s "$stalls" --argjson sh "$st_h" --argjson ss "$st_s" \
    '{tag: $tag, head: .git_sha, core_sha, rune_rev, tauri: $tauri, expo: $expo, xcode: .toolchain.xcode, dataset_hash,
      selftest: {hitches: $h, stalls: $s}, stall_control: {arm: $arm, hitches: $sh, stalls: $ss}, ios_selftest: true}' \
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

run_campaign() {
  git rev-parse --quiet --verify "refs/tags/$tag" >/dev/null || die "no tag $tag: freeze first"
  git diff --quiet "$tag" -- . ':(exclude)results' || die "the tree differs from $tag outside results/"
  local main arm ids id
  ids="$("$here/arms.sh" ids)" || die "arms.sh ids failed"
  main="$(dirname "$(git rev-parse --path-format=absolute --git-common-dir)")"
  git -C "$main" diff --quiet "$tag" -- . ':(exclude)results' || die "the main checkout differs from $tag: deploy builds from it"

  step notarize make notarize TAG="$tag"
  step deploy make -C "$main" deploy
  step verify make verify
  # Cost KPIs first: the builds want a host with load under 1, before any lane has run.
  for arm in $ids; do
    step "kpi-build $arm" make kpi-build ARM="$arm" CAMPAIGN="$tag"
    step "kpi-size $arm" make kpi-size ARM="$arm" CAMPAIGN="$tag"
    step "kpi-loc $arm" make kpi-loc ARM="$arm" CAMPAIGN="$tag"
    [[ "$arm" == *-hello ]] || step "arm-check $arm" make arm-check ARM="$arm" CAMPAIGN="$tag"
    [[ "$arm" == *-hello ]] || step "kpi-change $arm" make kpi-change ARM="$arm" CAMPAIGN="$tag"
  done
  # A clean build removes the build folder an arm shares with its twins and its other platform: build the Mac apps again,
  # as the deploy did, before a lane starts them.
  for arm in $("$here/arms.sh" macos); do
    step "rebuild $arm" make arm-release ARM="$arm"
  done
  for id in agent phone; do
    step "measure $id" make measure LANE="$id" ARMS=all CAMPAIGN="$tag" ${CAMPAIGN_ROUNDS:+ROUNDS="$CAMPAIGN_ROUNDS"}
  done
  step report-data make report-data CAMPAIGN="$tag"
  if [[ -f "$out/summary.json" ]]; then
    jq '[.cells[] | select(.status == "pending") | {lane, arm, kpi, reason}]' "$out/summary.json" >"$out/pending.json"
  fi
  step pack kpi_sampler pack --campaign "$tag" --results "$root/results"
  if ((${#failed[@]} > 0)); then
    die "$tag ran with failed steps: ${failed[*]}"
  fi
  say "$tag ran: commit results/$tag"
}

if [[ "$verb" == freeze ]]; then freeze; else run_campaign; fi
