# shellcheck shell=bash
# Sourced after lab-env.sh by mac-deploy.sh and lab-verify.sh: the outbox of built Mac arms that wait for the MacBook, and the last
# installed.json read from it. Both live outside the checkout, in $XDG_STATE_HOME/basalt-lab (default ~/.local/state).
# outbox/app-<key>-<version>.zip + .sha256 (what goes to the MacBook, sidecar written last) + .labsha (stays here).
LAB_STATE="${XDG_STATE_HOME:-$HOME/.local/state}/basalt-lab"
OUTBOX="$LAB_STATE/outbox"
SEEN_JSON="$LAB_STATE/installed.json"
# shellcheck disable=SC2034 # read by mac-deploy.sh
MAC_HOLD="$LAB_STATE/mac-hold" # exists: no Mac app leaves the outbox; holds the reason (mac-deploy.sh hold|release)
# shellcheck disable=SC2034 # read by deploy.sh and lab-verify.sh
DEPLOYED_SHA="$LAB_STATE/deployed" # HEAD of the last green deploy of every arm (deploy.sh)
# shellcheck disable=SC2034 # read by deploy.sh and lab-verify.sh
ARM_SHAS="$LAB_STATE/arms" # one file per arm id: HEAD of the last green deploy that named it in ARMS
DEPLOYING="$LAB_STATE/deploying" # one file per mac-deploy.sh run, named by its pid, listing its arms as "<key> <version>"
MACBOOK_AWAY=69   # macbook-file's exit for a MacBook that does not answer
MACBOOK_DENIED=77 # ssh reached the MacBook and the login failed: a broken key or host key, never pending

# macbook_denied <stderr file>: ssh reached the MacBook and the login failed.
macbook_denied() {
  grep -Eq 'Permission denied \(|Host key verification failed|Too many authentication failures' "$1" || return 1
  echo "macbook: ssh login failed: the MacBook answers but refuses this key or its host key does not match" >&2
}

macbook_host() { echo "${MACBOOK_SSH:-$(lab_env_get MACBOOK_SSH || true)}"; }

# macbook_sh <command>: the command in the MacBook's shell over MACBOOK_SSH, stdin passed through, with the exit codes of
# macbook for an away or refusing MacBook.
macbook_sh() {
  local err rc=0
  err="$(mktemp "${TMPDIR:-/tmp}/lab-ssh.XXXXXX")"
  ssh -o BatchMode=yes -o ConnectTimeout=8 "$(macbook_host)" "$1" 2>"$err" || rc=$?
  cat "$err" >&2
  if (( rc == 255 )); then
    rc=$MACBOOK_AWAY
    ! macbook_denied "$err" || rc=$MACBOOK_DENIED
  fi
  rm -f "$err"
  return "$rc"
}

# The MacBook's dataset manifest, the copy its apps seed from. The paths expand on the MacBook.
# shellcheck disable=SC2016
MACBOOK_DATASET='d="$HOME/BasaltLab/dataset"'

# macbook_manifest: the sha256 of that copy; "missing" for a dataset directory without one, "none" without a directory.
macbook_manifest() {
  local out
  out="$(macbook_sh "$MACBOOK_DATASET"'
if [ ! -d "$d" ]; then echo none; elif [ ! -f "$d/manifest.json" ]; then echo missing; else shasum -a 256 "$d/manifest.json"; fi')" || return
  echo "${out%% *}"
}

manifest_sha() { shasum -a 256 "$1" | cut -d' ' -f1; }

# macbook <args>: macbook-file, which reports every ssh failure as $MACBOOK_AWAY. A refused
# login is $MACBOOK_DENIED instead, told apart by what ssh wrote to stderr.
macbook() {
  local err rc=0
  err="$(mktemp "${TMPDIR:-/tmp}/lab-ssh.XXXXXX")"
  macbook-file "$@" 2>"$err" || rc=$?
  cat "$err" >&2
  if (( rc == MACBOOK_AWAY )) && macbook_denied "$err"; then
    rc=$MACBOOK_DENIED
  fi
  rm -f "$err"
  return "$rc"
}

# outbox_holds <key> <version>: a complete entry of this arm at this version waits.
outbox_holds() {
  [[ -f "$OUTBOX/app-$1-$2.zip" && -f "$OUTBOX/app-$1-$2.zip.sha256" ]]
}

# deploy_alive <pid>: a live mac-deploy.sh process has this pid. A run that died leaves its mark behind; a pid that another
# process has taken since (a reboot, a reused pid) is not that run, so its mark counts for nothing.
deploy_alive() {
  ps -o command= -p "$1" | grep -q mac-deploy.sh
}

# deploy_running <key> <version>: a deploy run that is alive builds or pushes this arm at this version. A failed deploy
# leaves no live mark, so it still fails verify.
deploy_running() {
  local f
  for f in "$DEPLOYING"/*; do
    if [[ -f "$f" ]] && deploy_alive "${f##*/}" && grep -Fxq "$1 $2" "$f"; then return 0; fi
  done
  return 1
}

# outbox_labsha: the LabSha of the newest waiting entry, empty when the outbox is empty.
outbox_labsha() {
  local newest="" f
  for f in "$OUTBOX"/*.zip.labsha; do
    [[ -f "$f" && -f "${f%.labsha}.sha256" ]] || continue
    [[ -z "$newest" || "$f" -nt "$newest" ]] && newest="$f"
  done
  [[ -z "$newest" ]] || cat "$newest"
}

# seen_apps: the MacBook's installed.json as last read, for when it is away.
seen_apps() {
  if [[ -f "$SEEN_JSON" ]]; then cat "$SEEN_JSON"; else echo '{"apps":[]}'; fi
}
