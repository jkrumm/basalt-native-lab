#!/usr/bin/env bash
# mac-deploy.sh [run] [id...]   make deploy: for each Mac arm whose version differs from the MacBook's installed.json,
#                               build it, Developer ID sign it, put it in the outbox and flush (ARMS=id,id limits it;
#                               FORCE=1 rebuilds and pushes an arm that is already current). A MacBook that does not
#                               answer leaves the arms in the outbox: "macbook: unreachable (pending)", exit 0
# mac-deploy.sh flush           push every outbox entry to the MacBook (make deploy, and the scheduled job of
#                               make outbox-setup); an away MacBook or a deferred install keeps it, exit 0. A refused ssh
#                               login is not away: deploy and flush fail. Both then copy dataset/manifest.json over the
#                               MacBook's copy when that one differs
# mac-deploy.sh hold <reason>   make mac-hold REASON=…: keep every Mac app in the outbox, exit 0, until release. Host-wide, for
#                               every checkout; tool and rating zips and the dataset manifest still go. It waits for a running push
# mac-deploy.sh release-hold    make mac-release: lift it; the next flush pushes what waits
# mac-deploy.sh release <id>    make arm-release ARM=<id>: the arm's release recipe in the Apple slot, then stamp
#                               CFBundleShortVersionString (0.1.N, scripts/arms.sh) and LabSha (short HEAD sha); never committed
# mac-deploy.sh build <id>      release and sign unless the built app already carries this version and sha, signed
# mac-deploy.sh push <id>       zip the built app to app-<arm>-<version>.zip with a .sha256 sidecar into the outbox
#                               (an older version of the arm leaves it), then flush: macbook-file put both into
#                               basalt-lab (sidecar last) and wait until the MacBook's installer took it
# mac-deploy.sh put <zip>       the same outbox and push for a tool-<name>-<version>.zip or rating-<campaign>.zip
# The outbox is $XDG_STATE_HOME/basalt-lab/outbox (scripts/lab-outbox.sh). The MacBook side is the installer of the delivery plan (docs/macbook.md of the dotfiles):
# it installs, keeps the old copy as .previous and rewrites installed.json. MACBOOK_SSH (env or the host env file) is the
# MacBook's ssh alias; the installer is synced first with `dotfiles-sync`.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$here/.." && pwd)"
# shellcheck source=lab-env.sh
source "$here/lab-env.sh"
# shellcheck source=lab-outbox.sh
source "$here/lab-outbox.sh"
arms="$here/arms.sh"
inbox="Inbox/mini/basalt-lab"
plist_buddy=/usr/libexec/PlistBuddy

die() { echo "mac-deploy: $*" >&2; exit 1; }

plist_get() { "$plist_buddy" -c "Print :$2" "$1/Contents/Info.plist" 2>/dev/null || true; }

plist_set() { # <app> <key> <value>
  "$plist_buddy" -c "Set :$2 $3" "$1/Contents/Info.plist" 2>/dev/null \
    || "$plist_buddy" -c "Add :$2 string $3" "$1/Contents/Info.plist"
}

sync_installer() {
  local host
  host="$(macbook_host)"
  if [[ -z "$host" ]]; then
    echo "mac-deploy: MACBOOK_SSH is not set: the MacBook's installer was not synced" >&2
    return 0
  fi
  ssh -o BatchMode=yes -o ConnectTimeout=15 "$host" dotfiles-sync >/dev/null \
    || echo "mac-deploy: dotfiles-sync on the MacBook failed (exit $?): pushing with the installer it has" >&2
}

release() { # <id>
  local id="$1" dir app ver sha
  dir="$("$arms" dir "$id")"
  app="$("$arms" app "$id")"
  ver="$("$arms" version "$id")"
  sha="$("$arms" sha)"
  "$here/apple-slot" --build make -C "$root/arms/$dir" release ARM="$id"
  [[ -d "$app" ]] || die "$id: the release recipe left no app at $app"
  plist_set "$app" CFBundleShortVersionString "$ver"
  plist_set "$app" LabSha "$sha"
  echo "release: $id $ver ($sha) $app"
}

current() { # <id>: the built app carries this version and sha and a Developer ID signature
  local id="$1" app info
  app="$("$arms" app "$id")"
  [[ -d "$app" ]] || return 1
  [[ "$(plist_get "$app" CFBundleShortVersionString)" == "$("$arms" version "$id")" ]] || return 1
  [[ "$(plist_get "$app" LabSha)" == "$("$arms" sha)" ]] || return 1
  info="$(codesign -dvv "$app" 2>&1)" || return 1
  grep -q '^Authority=Developer ID Application:' <<<"$info"
}

build() { # <id>
  local id="$1"
  if [[ "${FORCE:-}" != 1 ]] && current "$id"; then
    echo "build: $id is already built and signed at $("$arms" version "$id")"
    return 0
  fi
  release "$id"
  "$here/apple-slot" "$here/mac-sign.sh" "$("$arms" app "$id")"
}

# wait_installed <zip name>: until the installer moved the zip out of the inbox. Returns $MACBOOK_AWAY when the MacBook stops
# answering and 75 when the zip is still there at the deadline; a rejection drops the outbox entry and fails with its reason.
wait_installed() {
  local base="$1" deadline listing names why tmp rc started=$SECONDS
  deadline=$((SECONDS + ${DEPLOY_WAIT_S:-240}))
  while (( SECONDS < deadline )); do
    rc=0
    listing="$(macbook ls "$inbox" 2>&1)" || rc=$?
    (( rc != MACBOOK_AWAY )) || return "$MACBOOK_AWAY"
    (( rc == 0 )) || die "the MacBook inbox cannot be listed (macbook-file exit $rc): $listing"
    names="$(awk '{ print $NF }' <<<"$listing" | sed 's|.*/||')"
    if ! grep -Fxq "$base" <<<"$names"; then
      rc=0
      listing="$(macbook ls "$inbox/rejected" --newer $(( (SECONDS - started) / 60 + 2 )) 2>&1)" || rc=$?
      (( rc != MACBOOK_AWAY )) || return "$MACBOOK_AWAY"
      # no rejected/ folder yet is the usual case (exit 1, notfound); anything else is an unknown outcome
      if (( rc != 0 )) && ! { (( rc == 1 )) && grep -q notfound <<<"$listing"; }; then
        die "the MacBook's rejected folder cannot be listed (macbook-file exit $rc): $listing"
      fi
      if grep -Fq "$base.why" <<<"$listing"; then
        tmp="$(mktemp -d "${TMPDIR:-/tmp}/lab-why.XXXXXX")"
        macbook get "$inbox/rejected/$base.why" "$tmp" >/dev/null 2>&1 || true
        why="$(cat "$tmp/$base.why" 2>/dev/null || echo "no reason read")"
        rm -rf "$tmp"
        rm -f "$OUTBOX/$base" "$OUTBOX/$base.sha256" "$OUTBOX/$base.labsha"
        die "the installer rejected $base: $why"
      fi
      echo "push: the installer took $base"
      return 0
    fi
    sleep 5
  done
  return 75
}

# stage <id>: the signed app as an outbox entry, replacing any other version of the arm. Runs under the outbox lock.
stage() {
  local id="$1" app ver key base
  app="$("$arms" app "$id")"
  ver="$("$arms" version "$id")"
  key="$("$arms" key "$id")"
  [[ "$(plist_get "$app" CFBundleShortVersionString)" == "$ver" ]] || die "$id: the built app is not at $ver, run make arm-release ARM=$id"
  "$here/verify-signature.sh" "$app" --developer-id >/dev/null || die "$id: the built app is not Developer ID signed, nothing pushed"
  base="app-$key-$ver.zip"
  rm -f "$OUTBOX/app-$key-"*
  ditto -c -k --keepParent "$app" "$OUTBOX/$base"
  plist_get "$app" LabSha >"$OUTBOX/$base.labsha"
  (cd "$OUTBOX" && shasum -a 256 "$base" >"$base.sha256.part" && mv "$base.sha256.part" "$base.sha256")
}

# send <zip name>: one outbox entry to the MacBook and out of the outbox once installed.json has it. A zip that an
# interrupted push left in the inbox is not put again (macbook-file refuses an existing file). Returns $MACBOOK_AWAY or 75.
send() {
  local base="$1" key ver listing names have rc=0
  key="${base#app-}"; key="${key%-*}"
  ver="${base##*-}"; ver="${ver%.zip}"
  listing="$(macbook ls "$inbox" 2>&1)" || rc=$?
  (( rc != MACBOOK_AWAY )) || return "$MACBOOK_AWAY"
  names="$(awk '{ print $NF }' <<<"$listing" | sed 's|.*/||')"
  if ! grep -Fxq "$base" <<<"$names"; then
    macbook put "$OUTBOX/$base" --into basalt-lab || return $?
  fi
  if ! grep -Fxq "$base.sha256" <<<"$names"; then
    macbook put "$OUTBOX/$base.sha256" --into basalt-lab || return $?
  fi
  wait_installed "$base" || return $?
  # a tool or a rating set has no line in installed.json: leaving the inbox is its receipt
  if [[ "$base" != app-* ]]; then
    rm -f "$OUTBOX/$base" "$OUTBOX/$base.sha256"
    return 0
  fi
  listing="$("$here/lab-verify.sh" json)" || return $?
  have="$(jq -r --arg k "$key" '[.apps[] | select(.arm == $k)] | first | .version // ""' <<<"$listing")"
  [[ "$have" == "$ver" ]] || die "$key: the MacBook's installed.json says '$have' after the push, expected $ver"
  rm -f "$OUTBOX/$base" "$OUTBOX/$base.sha256" "$OUTBOX/$base.labsha"
}

waiting() { # [glob]: the outbox entries as "<key> <version>, ...", empty when none
  local f b list=""
  for f in "$OUTBOX"/${1:-*}.zip; do
    [[ -f "$f" && -f "$f.sha256" ]] || continue
    b="${f##*/}"; b="${b#app-}"; b="${b%.zip}"
    list+="${list:+, }${b%-*} ${b##*-}"
  done
  printf '%s' "$list"
}

# stage_file <zip>: a tool-<name>-<version>.zip or rating-<campaign>.zip as an outbox entry, replacing an older version of
# the same tool or the same campaign's set. Runs under the outbox lock.
stage_file() {
  local src="$1" base="${1##*/}"
  case "$base" in
    tool-*-*.zip) rm -f "$OUTBOX/${base%-*}-"* ;;
    rating-*.zip) rm -f "$OUTBOX/$base" "$OUTBOX/$base.sha256" ;;
    *) die "put takes tool-<name>-<version>.zip or rating-<campaign>.zip, not $base" ;;
  esac
  cp "$src" "$OUTBOX/$base"
  (cd "$OUTBOX" && shasum -a 256 "$base" >"$base.sha256.part" && mv "$base.sha256.part" "$base.sha256")
}

# drain [strict]: every outbox entry, under the outbox lock. An away MacBook keeps the outbox and succeeds; a zip the
# installer has not taken in time succeeds for the scheduled job (it retries) and fails a deploy (strict).
drain() {
  local f rc probe synced="" reason apps
  if [[ -e "$MAC_HOLD" ]]; then
    reason="$(cat "$MAC_HOLD")"
    apps="$(waiting 'app-*')"
    echo "macbook: held, no Mac app is pushed: $reason (make mac-release lifts it)${apps:+; pending: $apps}"
  fi
  for f in "$OUTBOX"/*.zip; do
    [[ -f "$f" && -f "$f.sha256" ]] || continue
    [[ "${f##*/}" != app-* || ! -e "$MAC_HOLD" ]] || continue
    rc=0
    probe="$(macbook ls 2>&1)" || rc=$?
    (( rc != MACBOOK_DENIED )) || die "nothing pushed, $(waiting) waits in the outbox: $probe"
    if (( rc == MACBOOK_AWAY )); then
      echo "macbook: unreachable (pending): $(waiting)"
      return 0
    fi
    [[ -n "$synced" ]] || { sync_installer; synced=1; }
    rc=0
    send "${f##*/}" || rc=$?
    case "$rc" in
      0) ;;
      "$MACBOOK_AWAY") echo "macbook: unreachable (pending): $(waiting)"; return 0 ;;
      75)
        [[ "${1:-}" != strict ]] || die "${f##*/} is still in the MacBook inbox after ${DEPLOY_WAIT_S:-240} s (a run holds the lock, or the installer is not loaded)"
        echo "flush: ${f##*/} is not installed yet, pending"
        return 0
        ;;
      *) die "${f##*/}: the push failed (exit $rc)" ;;
    esac
  done
}

# refresh_manifest: the MacBook's dataset manifest follows this checkout's (its installer fetches the dataset only for a
# manifest it has not fetched yet, so a copy that differs stays). Not during a measured run, and never without a dataset
# directory there. An away MacBook is a later run's work.
refresh_manifest() {
  local src="$root/dataset/manifest.json" have want rc=0
  [[ -f "$src" && -n "$(macbook_host)" ]] || return 0
  have="$(macbook_manifest)" || rc=$?
  (( rc != MACBOOK_AWAY )) || return 0
  (( rc == 0 )) || die "the MacBook's dataset manifest could not be read (ssh exit $rc)"
  want="$(manifest_sha "$src")"
  [[ "$have" != none && "$have" != "$want" ]] || return 0
  # checked before the move: a cut connection ends cat like a finished file
  macbook_sh "$MACBOOK_DATASET"'
[ ! -e "$HOME/BasaltLab/run.lock" ] || exit 75
new="$d/manifest.json.new.$$"
cat >"$new" && [ "$(shasum -a 256 "$new" | cut -d" " -f1)" = '"$want"' ] && mv -f "$new" "$d/manifest.json" || { rm -f "$new"; exit 1; }' <"$src" || rc=$?
  case "$rc" in
    0) echo "manifest: the MacBook's copy is now ${want:0:12}" ;;
    75) echo "manifest: a run holds the MacBook's lock, its copy stays for now" ;;
    "$MACBOOK_AWAY") ;;
    *) die "the MacBook's dataset manifest could not be written (ssh exit $rc)" ;;
  esac
}

# hold <reason>: under the outbox lock, so no push is under way when it returns
hold() {
  printf '%s\n' "$1" >"$MAC_HOLD"
  echo "mac-hold: set, no Mac app is pushed until make mac-release: $1"
}

release_hold() {
  if [[ ! -e "$MAC_HOLD" ]]; then echo "mac-release: no hold is set"; return 0; fi
  rm "$MAC_HOLD"
  echo "mac-release: lifted, the next flush pushes what waits"
}

# Staging and pushing hold one lock: make deploy and the scheduled job share the outbox and the MacBook's inbox.
locked() { # <verb> [args]
  mkdir -p "$OUTBOX"
  lockf -k -t 900 "$LAB_STATE/outbox.lock" "$here/mac-deploy.sh" "$@"
}

# mark_deploying <ids>: this run's Mac arms at the versions it builds, in a file named by its pid, until the run ends (the EXIT
# trap). Marks of runs that are gone are cleared here.
mark_deploying() {
  local f id
  mkdir -p "$DEPLOYING"
  for f in "$DEPLOYING"/*; do
    if [[ -f "$f" ]] && ! deploy_alive "${f##*/}"; then rm -f "$f"; fi
  done
  deploy_mark="$DEPLOYING/$$"
  trap 'rm -f "$deploy_mark"' EXIT
  for id in $1; do
    printf '%s %s\n' "$("$arms" key "$id")" "$("$arms" version "$id")"
  done >"$deploy_mark"
}

run() { # [id...]
  local ids id key ver have state rc=0
  LAB_REV="$("$arms" rev)" # one pin for the run: a commit that lands mid-build does not move the version it stages
  export LAB_REV
  ids="$("$arms" select "$@")"
  mark_deploying "$ids"
  [[ -n "$ids" ]] || die "no Mac arms (arms/*/arm.toml with platform = \"macos\")"
  state="$("$here/lab-verify.sh" json)" || rc=$?
  if (( rc == MACBOOK_AWAY )); then
    state="$(seen_apps)"
  elif (( rc != 0 )); then
    exit "$rc"
  fi
  for id in $ids; do
    key="$("$arms" key "$id")"
    ver="$("$arms" version "$id")"
    have="$(jq -r --arg k "$key" '[.apps[] | select(.arm == $k)] | first | .version // ""' <<<"$state")"
    if [[ "${FORCE:-}" != 1 ]]; then
      if [[ "$have" == "$ver" ]]; then
        echo "deploy: $id $ver is on the MacBook already"
        continue
      fi
      if outbox_holds "$key" "$ver"; then
        echo "deploy: $id $ver is in the outbox already"
        continue
      fi
    fi
    build "$id"
    locked __stage "$id"
  done
  locked __drain strict
  refresh_manifest
}

verb="${1:-run}"
case "$verb" in
  release) release "${2:?usage: mac-deploy.sh release <id>}" ;;
  build) build "${2:?usage: mac-deploy.sh build <id>}" ;;
  push)
    locked __stage "${2:?usage: mac-deploy.sh push <id>}"
    locked __drain strict
    ;;
  put)
    locked __stage_file "${2:?usage: mac-deploy.sh put <zip>}"
    locked __drain strict
    ;;
  flush)
    locked __drain
    refresh_manifest
    ;;
  hold) locked __hold "${2:?usage: mac-deploy.sh hold <reason>}" ;;
  release-hold) locked __release_hold ;;
  __hold) hold "$2" ;;
  __release_hold) release_hold ;;
  __stage) stage "$2" ;;
  __stage_file) stage_file "$2" ;;
  __drain) drain "${2:-}" ;;
  run) shift || true; run "$@" ;;
  *) run "$@" ;;
esac
