#!/usr/bin/env bash
# mac-deploy.sh [run] [id...]   make deploy: for each Mac arm whose version differs from the MacBook's installed.json,
#                               build it, Developer ID sign it and push it (ARMS=id,id limits it; FORCE=1 rebuilds and
#                               pushes an arm that is already current)
# mac-deploy.sh release <id>    make arm-release ARM=<id>: the arm's release recipe in the Apple slot, then stamp
#                               CFBundleShortVersionString (0.1.N, scripts/arms.sh) and LabSha (short HEAD sha); never committed
# mac-deploy.sh build <id>      release and sign unless the built app already carries this version and sha, signed
# mac-deploy.sh push <id>       zip the built app to app-<arm>-<version>.zip with a .sha256 sidecar, macbook-file put both
#                               into basalt-lab (sidecar last), wait until the MacBook's installer took it
# Zips land in build/deliver. The MacBook side is the installer of the delivery plan (docs/macbook.md of the dotfiles):
# it installs, keeps the old copy as .previous and rewrites installed.json. MACBOOK_SSH (env or the host env file) is the
# MacBook's ssh alias; the installer is synced first with `dotfiles-sync`.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$here/.." && pwd)"
# shellcheck source=lab-env.sh
source "$here/lab-env.sh"
arms="$here/arms.sh"
out="${DELIVER_OUT:-$root/build/deliver}"
inbox="Inbox/mini/basalt-lab"
plist_buddy=/usr/libexec/PlistBuddy

die() { echo "mac-deploy: $*" >&2; exit 1; }

plist_get() { "$plist_buddy" -c "Print :$2" "$1/Contents/Info.plist" 2>/dev/null || true; }

plist_set() { # <app> <key> <value>
  "$plist_buddy" -c "Set :$2 $3" "$1/Contents/Info.plist" 2>/dev/null \
    || "$plist_buddy" -c "Add :$2 string $3" "$1/Contents/Info.plist"
}

sync_installer() {
  local host="${MACBOOK_SSH:-$(lab_env_get MACBOOK_SSH || true)}"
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
  "$here/apple-slot" make -C "$root/arms/$dir" release ARM="$id"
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
  "$here/mac-sign.sh" "$("$arms" app "$id")"
}

wait_installed() { # <zip name>: until the installer moved the zip out of the inbox; a rejection fails with its reason
  local base="$1" deadline listing names why tmp rc started=$SECONDS
  deadline=$((SECONDS + ${DEPLOY_WAIT_S:-240}))
  while (( SECONDS < deadline )); do
    rc=0
    listing="$(macbook-file ls "$inbox" 2>&1)" || rc=$?
    (( rc == 0 )) || die "the MacBook inbox cannot be listed (macbook-file exit $rc): $listing"
    names="$(awk '{ print $NF }' <<<"$listing" | sed 's|.*/||')"
    if ! grep -Fxq "$base" <<<"$names"; then
      rc=0
      listing="$(macbook-file ls "$inbox/rejected" --newer $(( (SECONDS - started) / 60 + 2 )) 2>&1)" || rc=$?
      # no rejected/ folder yet is the usual case (exit 1, notfound); anything else is an unknown outcome
      if (( rc != 0 )) && ! { (( rc == 1 )) && grep -q notfound <<<"$listing"; }; then
        die "the MacBook's rejected folder cannot be listed (macbook-file exit $rc): $listing"
      fi
      if grep -Fq "$base.why" <<<"$listing"; then
        tmp="$(mktemp -d "${TMPDIR:-/tmp}/lab-why.XXXXXX")"
        macbook-file get "$inbox/rejected/$base.why" "$tmp" >/dev/null 2>&1 || true
        why="$(cat "$tmp/$base.why" 2>/dev/null || echo "no reason read")"
        rm -rf "$tmp"
        die "the installer rejected $base: $why"
      fi
      echo "push: the installer took $base"
      return 0
    fi
    sleep 5
  done
  die "$base is still in the MacBook inbox after ${DEPLOY_WAIT_S:-240} s (a run holds the lock, or the installer is not loaded)"
}

push() { # <id>
  local id="$1" app ver key base have
  app="$("$arms" app "$id")"
  ver="$("$arms" version "$id")"
  key="$("$arms" key "$id")"
  [[ "$(plist_get "$app" CFBundleShortVersionString)" == "$ver" ]] || die "$id: the built app is not at $ver, run make arm-release ARM=$id"
  "$here/verify-signature.sh" "$app" --developer-id >/dev/null || die "$id: the built app is not Developer ID signed, nothing pushed"
  base="app-$key-$ver.zip"
  mkdir -p "$out"
  rm -f "$out/$base" "$out/$base.sha256"
  ditto -c -k --keepParent "$app" "$out/$base"
  (cd "$out" && shasum -a 256 "$base" >"$base.sha256")
  macbook-file put "$out/$base" --into basalt-lab
  macbook-file put "$out/$base.sha256" --into basalt-lab
  wait_installed "$base"
  have="$("$here/lab-verify.sh" json | jq -r --arg k "$key" '[.apps[] | select(.arm == $k)] | first | .version // ""')"
  [[ "$have" == "$ver" ]] || die "$id: the MacBook's installed.json says '$have' after the push, expected $ver"
}

run() { # [id...]
  local ids id key ver have state
  ids="$("$arms" select "$@")"
  [[ -n "$ids" ]] || die "no Mac arms (arms/*/arm.toml with platform = \"macos\")"
  sync_installer
  state="$("$here/lab-verify.sh" json)"
  for id in $ids; do
    key="$("$arms" key "$id")"
    ver="$("$arms" version "$id")"
    have="$(jq -r --arg k "$key" '[.apps[] | select(.arm == $k)] | first | .version // ""' <<<"$state")"
    if [[ "$have" == "$ver" && "${FORCE:-}" != 1 ]]; then
      echo "deploy: $id $ver is on the MacBook already"
      continue
    fi
    build "$id"
    push "$id"
  done
}

verb="${1:-run}"
case "$verb" in
  release) release "${2:?usage: mac-deploy.sh release <id>}" ;;
  build) build "${2:?usage: mac-deploy.sh build <id>}" ;;
  push) push "${2:?usage: mac-deploy.sh push <id>}" ;;
  run) shift || true; run "$@" ;;
  *) run "$@" ;;
esac
