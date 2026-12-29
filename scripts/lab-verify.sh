#!/usr/bin/env bash
# lab-verify.sh [id...]   print each Mac arm as the MacBook holds it (arm, version, LabSha, quarantine). An arm whose
#                         wanted version waits in the outbox is pending; a MacBook that does not answer prints
#                         "macbook: unreachable (pending)" and is judged by its installed.json as last read. An arm that a running
#                         deploy builds or pushes at its version is pending too; a deploy that died is not. One line gives the sha256
#                         of the MacBook's dataset manifest and whether it is this checkout's. Exit 1 when a
#                         Mac arm is neither installed nor pending at the version this checkout builds.
#                         Then the iPhone table (scripts/ios-deploy.sh table): an away phone prints "iphone: unreachable
#                         (pending)", a busy Apple slot "iphone: busy (pending)"; neither fails. Named ids of one platform leave the other platform's part out
# lab-verify.sh json      the MacBook's installed.json on stdout ({"apps":[]} when nothing is installed yet); exit 69
#                         when the MacBook does not answer
# lab-verify.sh version   the LabSha of the newest build waiting in the outbox, else of the newest install (as last read
#                         when the MacBook is away): make version; "none" and exit 1 without one. A later commit that
#                         a whole make deploy went through, with no change for a Mac arm since that LabSha, is printed
#                         instead: the Mac builds, installed or waiting in the outbox, hold it already. FACTORY_COMMITS
#                         (shas the factory asks about, set by its ship gate and Watch): when every arm each of them changes
#                         was deployed from it or a later commit (a whole deploy, or ARMS), the newest of them is printed
# Test seam: LAB_INSTALLED_JSON=<file> reads that file instead of the MacBook.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lab-env.sh
source "$here/lab-env.sh"
# shellcheck source=lab-outbox.sh
source "$here/lab-outbox.sh"
installed_json() {
  if [[ -n "${LAB_INSTALLED_JSON:-}" ]]; then
    cat "$LAB_INSTALLED_JSON"
    return
  fi
  local tmp out rc=0
  tmp="$(mktemp -d "${TMPDIR:-/tmp}/lab-verify.XXXXXX")"
  # shellcheck disable=SC2088  # macbook-file expands the ~ itself: it is the MacBook's home
  out="$(macbook get "~/Applications/Basalt Lab/installed.json" "$tmp" 2>&1)" || rc=$?
  if (( rc == 1 )) && grep -q notfound <<<"$out"; then
    echo '{"apps":[]}' >"$tmp/installed.json"
    rc=0
  fi
  if (( rc == 0 )); then
    mkdir -p "$LAB_STATE"
    cp "$tmp/installed.json" "$SEEN_JSON"
    cat "$tmp/installed.json"
  elif (( rc != MACBOOK_AWAY )); then
    echo "lab-verify: the MacBook's installed.json could not be read (macbook-file exit $rc): $out" >&2
    rc=1
  fi
  rm -rf "$tmp"
  return "$rc"
}

# read_apps: sets $state and $is_away, from the MacBook or from what was last seen there.
read_apps() {
  local rc=0
  is_away=0
  state="$(installed_json)" || rc=$?
  if (( rc == MACBOOK_AWAY )); then
    is_away=1
    state="$(seen_apps)"
  elif (( rc != 0 )); then
    exit 1
  fi
}

# manifest_line: what dataset manifest the MacBook holds. Reported, never a failure: deploy and flush refresh it.
manifest_line() {
  local have want rc=0
  if (( is_away )); then echo "macbook: dataset manifest unknown (unreachable)"; return; fi
  if [[ -z "$(macbook_host)" ]]; then echo "macbook: dataset manifest unknown (MACBOOK_SSH is not set)"; return; fi
  have="$(macbook_manifest)" || rc=$?
  if (( rc != 0 )); then echo "macbook: dataset manifest unknown (ssh exit $rc)"; return; fi
  case "$have" in
    none) echo "macbook: dataset manifest none (no dataset there)" ;;
    missing) echo "macbook: dataset manifest missing" ;;
    *)
      want="$(manifest_sha "$here/../dataset/manifest.json")"
      if [[ "$have" == "$want" ]]; then
        echo "macbook: dataset manifest sha256=$have  ok"
      else
        echo "macbook: dataset manifest sha256=$have  differs from this checkout's $want"
      fi
      ;;
  esac
}

# deployed_or <labsha>: the sha of the last whole deploy where it descends from <labsha> and no Mac arm's version counts a
# change in between (an iPhone-only or script commit rebuilds nothing), else <labsha>.
deployed_or() {
  local base="$1" head root id dir paths=(core tokens)
  root="$here/.."
  head="$(cat "$DEPLOYED_SHA" 2>/dev/null || true)"
  for id in $("$here/arms.sh" macos); do
    dir="$("$here/arms.sh" dir "$id")"
    paths+=("arms/${dir%%/*}")
  done
  if [[ -n "$head" ]] && git -C "$root" merge-base --is-ancestor "$base" "$head" 2>/dev/null &&
    git -C "$root" diff --quiet "$base" "$head" -- "${paths[@]}"; then
    echo "$head"
  else
    echo "$base"
  fi
}

# holds <id> <commit>: a green deploy of the arm, whole or by ARMS, was at the commit or later
holds() {
  local sha
  for sha in "$(cat "$DEPLOYED_SHA" 2>/dev/null || true)" "$(cat "$ARM_SHAS/$1" 2>/dev/null || true)"; do
    if [[ -n "$sha" ]] && git -C "$here/.." merge-base --is-ancestor "$2" "$sha" 2>/dev/null; then return 0; fi
  done
  return 1
}

# asked_held: the newest of FACTORY_COMMITS when every arm each of them changed (its arm directory, core, tokens) holds it
asked_held() {
  local c id dir newest="" root="$here/.."
  for c in $FACTORY_COMMITS; do
    git -C "$root" rev-parse -q --verify "$c^{commit}" >/dev/null || return 1
    for id in $("$here/arms.sh" ids); do
      dir="$("$here/arms.sh" dir "$id")"
      if git -C "$root" diff --quiet "$c^1" "$c" -- "arms/${dir%%/*}" core tokens 2>/dev/null; then continue; fi
      holds "$id" "$c" || return 1
    done
    if [[ -z "$newest" ]] || git -C "$root" merge-base --is-ancestor "$newest" "$c"; then newest="$c"; fi
  done
  for c in $FACTORY_COMMITS; do
    git -C "$root" merge-base --is-ancestor "$c" "$newest" || return 1
  done
  [[ -n "$newest" ]] && echo "$newest"
}

verb="${1:-}"
case "$verb" in
  json) installed_json ;;
  version)
    sha="$(outbox_labsha)"
    if [[ -z "$sha" ]]; then
      read_apps
      sha="$(jq -r '[.apps[]] | sort_by(.installed_at) | last | .labsha // empty' <<<"$state")"
    fi
    [[ -n "$sha" ]] || { echo none; exit 1; }
    sha="$(deployed_or "$sha")"
    if [[ -n "${FACTORY_COMMITS:-}" ]] && asked="$(asked_held)" &&
      ! git -C "$here/.." merge-base --is-ancestor "$asked" "$sha" 2>/dev/null; then
      sha="$asked"
    fi
    echo "$sha"
    ;;
  *)
    ids="$("$here/arms.sh" pick macos "$@")"
    ios_ids="$("$here/arms.sh" pick ios "$@")"
    stale=0
    if [[ -n "$ids" || $# -eq 0 ]]; then
      read_apps
      (( is_away == 0 )) || echo "macbook: unreachable (pending)"
      # with a fixture installed.json nothing touches the MacBook
      [[ -n "${LAB_INSTALLED_JSON:-}" || ! -f "$here/../dataset/manifest.json" ]] || manifest_line
    fi
    for id in $ids; do
      key="$("$here/arms.sh" key "$id")"
      want="$("$here/arms.sh" version "$id")"
      row="$(jq -r --arg k "$key" '[.apps[] | select(.arm == $k)] | first // empty
        | "\(.version) \(.labsha) \(if .quarantine == "absent" then "false" else "true" end)"' <<<"$state")"
      have="" labsha="" quarantine=""
      [[ -z "$row" ]] || read -r have labsha quarantine <<<"$row"
      if [[ "$have" == "$want" ]]; then
        verdict=ok
        (( is_away == 0 )) || verdict="ok (last seen)"
      elif outbox_holds "$key" "$want"; then
        printf '%-12s version=%s waits in the outbox  PENDING\n' "$id" "$want"
        continue
      elif deploy_running "$key" "$want"; then
        printf '%-12s version=%s is being deployed  PENDING\n' "$id" "$want"
        continue
      elif [[ -z "$row" ]]; then
        printf '%-12s not installed, expected %s  STALE\n' "$id" "$want"
        stale=1
        continue
      else
        verdict="STALE, expected $want"
        stale=1
      fi
      printf '%-12s version=%s labsha=%s quarantine=%s  %s\n' "$id" "$have" "$labsha" "$quarantine" "$verdict"
    done
    if [[ -n "$ios_ids" ]]; then
      # shellcheck disable=SC2086  # ids are arm ids: no spaces, one word each
      "$here/ios-deploy.sh" table $ios_ids || stale=1
    fi
    exit "$stale"
    ;;
esac
