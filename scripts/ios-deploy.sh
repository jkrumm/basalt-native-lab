#!/usr/bin/env bash
# ios-deploy.sh run [id...]     the iPhone part of make deploy: for each iPhone arm whose version differs from the paired
#                               iPhone's, build it development signed and install it with devicectl (ARMS limits it; FORCE=1
#                               reinstalls a current arm). Never launches: launch needs the phone unlocked. An unreachable
#                               phone is a skip, exit 0; a failed build or install exits 1
# ios-deploy.sh device <id>     make arm-device ARM=<id>: the arm's device recipe, the version (0.1.N, scripts/arms.sh) and
#                               LabSha (short HEAD sha) stamped by the build; never committed
# The recipe runs outside the Apple slot and takes it for its own steps, so a compile it runs as apple-slot --build holds no
# Apple slot. Here only the devicectl calls take it.
# ios-deploy.sh table [id...]   make verify's iPhone table: arm, installed version, expected version; "iphone: unreachable
#                               (pending)" and exit 0 when the phone is away; "iphone: busy (pending)" and exit 0 when no Apple slot
#                               comes within LAB_VERIFY_LOCK_WAIT seconds (default 180); exit 1 when it answers and an arm is stale
# Every arm of a run gets one line in $XDG_STATE_HOME/basalt-lab/deploy-ios.jsonl (default ~/.local/state; a run the Apple
# slot fails on writes none):
#   {at, arm, version, result: installed|skipped, reason}, labsha on an installed line (the phone lane compares it)
# A current version with no installed line to name its LabSha is built and installed again.   reasons: device unavailable, current, build failed, install failed, held: <the arm file's reason>
# The device resolves through scripts/lab-device.sh (a paired iPhone whose tunnel is not unavailable; an idle one counts).
#   LAB_DEVICE=<id>   use that device; LAB_DEVICE=none force the unreachable path (the test)
#   LAB_IOS_APPS_JSON=<file>  test seam: read the phone's app list from that file instead of devicectl
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$here/.." && pwd)"
# shellcheck source=lab-env.sh
source "$here/lab-env.sh"
# shellcheck source=lab-device.sh
source "$here/lab-device.sh"
arms="$here/arms.sh"
log_file="${XDG_STATE_HOME:-$HOME/.local/state}/basalt-lab/deploy-ios.jsonl"
plist_buddy=/usr/libexec/PlistBuddy
unreachable="device unavailable"
apps_file=""
dev=""

die() { echo "ios-deploy: $*" >&2; exit 1; }

cleanup() { [[ -z "$apps_file" || -n "${LAB_IOS_APPS_JSON:-}" ]] || rm -f "$apps_file"; }
trap cleanup EXIT

plist_get() { "$plist_buddy" -c "Print :$2" "$1/Info.plist" 2>/dev/null || true; }

record() { # <arm> <version> <installed|skipped> <reason> [<labsha>]
  mkdir -p "$(dirname "$log_file")"
  jq -nc --arg at "$(date -u +%FT%TZ)" --arg arm "$1" --arg version "$2" --arg result "$3" --arg reason "$4" --arg labsha "${5:-}" \
    '{at: $at, arm: $arm, version: $version, result: $result, reason: $reason} + (if $labsha == "" then {} else {labsha: $labsha} end)' >>"$log_file"
  echo "deploy-ios: $1 $2 $3${4:+, $4}"
}

# Sets $dev and $apps_file when the phone answers; returns 1 when it does not (no device, tunnel unavailable, devicectl fails).
reach_phone() {
  if [[ -n "${LAB_IOS_APPS_JSON:-}" ]]; then
    dev=fixture
    apps_file="$LAB_IOS_APPS_JSON"
    return 0
  fi
  [[ "${LAB_DEVICE:-}" != none ]] || return 1
  if [[ -n "${LAB_DEVICE:-}" ]]; then export BASALT_LAB_DEVICE_ID="$LAB_DEVICE"; fi
  apps_file="$(mktemp "${TMPDIR:-/tmp}/lab-ios-apps.XXXXXX")"
  local rc=0
  # Only 69 is "the phone does not answer"; any other code is the slot's own (75 no slot) and fails the run.
  dev="$("$here/apple-slot" "$0" _reach "$apps_file" | tail -n 1)" || rc=$?
  (( rc == 0 || rc == 69 )) || die "the Apple slot failed with exit $rc"
  return "$rc"
}

list_apps() { # <device> <json file>
  xcrun devicectl device info apps --device "$1" --timeout 60 --quiet --json-output "$2" >/dev/null 2>&1
}

installed_version() { # <bundle id>: the version the phone holds, empty when the app is not installed
  jq -r --arg b "$1" '[.result.apps[]? | select(.bundleIdentifier == $b)] | first | .version // ""' "$apps_file"
}

release() { # <id>: returns 1 with a message when the recipe or a stamp check fails (run records that as "build failed")
  local id="$1" dir app ver sha bundle
  dir="$("$arms" dir "$id")"
  app="$("$arms" app "$id")"
  ver="$("$arms" version "$id")"
  sha="$("$arms" sha)"
  bundle="$("$arms" bundle "$id")"
  env LAB_VERSION="$ver" LAB_SHA="$sha" make -C "$root/arms/$dir" device ARM="$id" \
    || { echo "ios-deploy: $id: the device recipe failed" >&2; return 1; }
  [[ -d "$app" ]] || { echo "ios-deploy: $id: the device recipe left no app at $app" >&2; return 1; }
  [[ "$(plist_get "$app" CFBundleShortVersionString)" == "$ver" ]] || { echo "ios-deploy: $id: the built app is not at $ver (the recipe must stamp LAB_VERSION)" >&2; return 1; }
  [[ "$(plist_get "$app" LabSha)" == "$sha" ]] || { echo "ios-deploy: $id: the built app does not carry LabSha $sha (the recipe must stamp LAB_SHA)" >&2; return 1; }
  [[ "$(plist_get "$app" CFBundleIdentifier)" == "$bundle" ]] || { echo "ios-deploy: $id: the built app is $(plist_get "$app" CFBundleIdentifier), arm.toml says $bundle" >&2; return 1; }
  echo "device: $id $ver ($sha) $app"
}

current() { # <id>: the built app carries this version and sha and a development signature
  local id="$1" app info
  app="$("$arms" app "$id")"
  [[ -d "$app" ]] || return 1
  [[ "$(plist_get "$app" CFBundleShortVersionString)" == "$("$arms" version "$id")" ]] || return 1
  [[ "$(plist_get "$app" LabSha)" == "$("$arms" sha)" ]] || return 1
  info="$(codesign -dvv "$app" 2>&1)" || return 1
  grep -q '^Authority=Apple Development:' <<<"$info"
}

build() { # <id>
  local id="$1"
  if [[ "${FORCE:-}" != 1 ]] && current "$id"; then
    echo "build: $id is already built and signed at $("$arms" version "$id")"
    return 0
  fi
  release "$id" || return 1
}

recorded() { # <id> <version>: an installed line names the LabSha of that version
  [[ -f "$log_file" ]] && jq -es --arg a "$1" --arg v "$2" 'any(.[]; .arm == $a and .version == $v and .result == "installed" and (.labsha // "") != "")' "$log_file" >/dev/null
}

install_arm() { # <id>: install and prove the phone now reports the built version
  local id="$1" app ver bundle
  app="$("$arms" app "$id")"
  ver="$("$arms" version "$id")"
  bundle="$("$arms" bundle "$id")"
  cleanup
  apps_file="$(mktemp "${TMPDIR:-/tmp}/lab-ios-apps.XXXXXX")"
  "$here/apple-slot" "$0" _install "$dev" "$app" "$apps_file" || return 1
  [[ "$(installed_version "$bundle")" == "$ver" ]]
}

run() { # [id...]
  local ids id ver bundle have hold failed=0
  LAB_REV="$("$arms" rev)" # one pin for the run: the version each arm is built and checked at does not move
  export LAB_REV
  ids="$("$arms" select-ios "$@")"
  [[ -n "$ids" ]] || die "no iPhone arms (arms/*/arm*.toml with platform = \"ios\")"
  reach_phone || { cleanup; apps_file=""; }
  for id in $ids; do
    ver="$("$arms" version "$id")"
    hold="$("$arms" field "$id" hold)"
    if [[ -n "$hold" && "${FORCE:-}" != 1 ]]; then
      record "$id" "$ver" skipped "held: $hold"
      continue
    fi
    if [[ -z "$apps_file" ]]; then
      record "$id" "$ver" skipped "$unreachable"
      continue
    fi
    bundle="$("$arms" bundle "$id")"
    have="$(installed_version "$bundle")"
    if [[ "$have" == "$ver" && "${FORCE:-}" != 1 ]] && recorded "$id" "$ver"; then
      record "$id" "$ver" skipped current
      continue
    fi
    if ! build "$id"; then
      record "$id" "$ver" skipped "build failed"
      failed=1
      continue
    fi
    if install_arm "$id"; then
      record "$id" "$ver" installed "" "$(plist_get "$("$arms" app "$id")" LabSha)"
    else
      record "$id" "$ver" skipped "install failed"
      failed=1
    fi
  done
  exit "$failed"
}

table() { # [id...]
  local ids id ver bundle have hold stale=0 rc=0 verify_wait="${LAB_VERIFY_LOCK_WAIT:-180}"
  ids="$("$arms" select-ios "$@")"
  [[ -n "$ids" ]] || return 0
  if [[ -z "${LAB_APPLE_SLOT:-}${LAB_IOS_IN_SLOT:-}" && "${LAB_DEVICE:-}" != none && -z "${LAB_IOS_APPS_JSON:-}" ]]; then
    # A read: it waits at most verify_wait seconds for the Apple slot, then reports the phone busy (pending).
    LAB_IOS_IN_SLOT=1 FACTORY_SLOT_WAIT_MS=$(( verify_wait * 1000 )) "$here/apple-slot" "$0" table "$@" || rc=$?
    if (( rc == 75 )); then echo "iphone: busy (pending), no Apple slot within ${verify_wait} s"; return 0; fi
    return "$rc"
  fi
  if ! reach_phone; then
    cleanup
    echo "iphone: unreachable (pending)"
    return 0
  fi
  for id in $ids; do
    ver="$("$arms" version "$id")"
    bundle="$("$arms" bundle "$id")"
    have="$(installed_version "$bundle")"
    hold="$("$arms" field "$id" hold)"
    if [[ -n "$hold" && "$have" != "$ver" ]]; then
      printf '%-12s held: %s (pending)\n' "$id" "$hold"
    elif [[ -z "$have" ]]; then
      printf '%-12s not installed, expected %s  STALE\n' "$id" "$ver"
      stale=1
    elif [[ "$have" != "$ver" ]]; then
      printf '%-12s version=%s expected=%s  STALE\n' "$id" "$have" "$ver"
      stale=1
    else
      printf '%-12s version=%s expected=%s  ok\n' "$id" "$have" "$ver"
    fi
  done
  return "$stale"
}

verb="${1:-run}"
[[ $# -gt 0 ]] && shift
case "$verb" in
  run) run "$@" ;;
  device) release "${1:?usage: ios-deploy.sh device <id>}" || exit 1 ;;
  table) table "$@" ;;
  _reach) # inside the Apple slot: prints the device id and writes its app list to <json file>
    dev="$(device_id 2>/dev/null)" || exit 69
    list_apps "$dev" "$1" || exit 69
    echo "$dev"
    ;;
  _install) # inside the Apple slot: <device> <app> <json file>
    xcrun devicectl device install app --device "$1" "$2" >&2 || exit 1
    list_apps "$1" "$3" || exit 1
    ;;
  *) echo "usage: ios-deploy.sh run|device|table [id...]" >&2; exit 2 ;;
esac
