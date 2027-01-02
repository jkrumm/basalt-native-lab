#!/usr/bin/env bash
# headless.sh mac prepare|tree|shot|input, headless.sh phone input: the Exact arm's testability commands (spec/arm-toml.md).
# The Mac ones run the development build with its window hidden and talk to its control socket, which a release build does not
# have; the phone's plays app.test.contract with the engine for iOS and no app. Exact prints no accessibility tree, and the
# phone app's element tree only from a simulator it owns.
set -euo pipefail
usage() { echo "usage: headless.sh mac prepare|tree|shot|input | phone input" >&2; exit 2; }
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
app="$root/arms/exact/app"
bin="$app/.exact/build/macos/BasaltLabexact.app/Contents/MacOS/BasaltLabexact"

start() {
  work="$(mktemp -d "${TMPDIR:-/tmp}/exact-headless.XXXXXX")"
  trap stop EXIT
  # The app keeps its database in Application Support, which follows CFFIXED_USER_HOME: the run leaves the user's alone.
  export BASALT_LAB_HOME="$work/home" CFFIXED_USER_HOME="$work/home" LAB_DATASET_DIR="${LAB_DATASET_DIR:-$root/dataset/images}"
  "$bin" --exact-background --exact-control-socket "$work/s" >"$work/log" 2>&1 &
  pid=$!
  local deadline=$((SECONDS + 30))
  until [[ -S "$work/s" ]] && ask '{"op":"ping"}' >"$work/ping"; do
    kill -0 "$pid" || fail "the app ended"
    (( SECONDS < deadline )) || fail "no control socket: is $bin a release build?"
    sleep 0.1
  done
  until_shown Photos
}

stop() {
  ! kill -0 "$pid" 2>/dev/null || kill "$pid"
  rm -rf "$work"
}

fail() { cat "$work/log" >&2; echo "headless.sh: $1" >&2; exit 1; }

ask() { printf '%s\n' "$1" | nc -U "$work/s"; }

must() { # <command>: its reply, which has to be ok
  local reply
  reply="$(ask "$1")"
  jq -e .ok <<<"$reply" >/dev/null || fail "$1: $reply"
  printf '%s\n' "$reply"
}

until_shown() { # <text>: an action can finish after its reply
  local deadline=$((SECONDS + 20))
  until must '{"op":"show"}' | jq -e --arg text "$1" '.texts | index($text)' >/dev/null; do
    (( SECONDS < deadline )) || fail "$1 never showed"
    sleep 0.1
  done
}

until_laid_out() { # <test id>
  local deadline=$((SECONDS + 20)) reply
  until reply="$(must "$(jq -cn --arg id "$1" '{op: "layout", testId: $id}')")" && [[ "$reply" == *"\"$1\""* ]]; do
    (( SECONDS < deadline )) || fail "$1 never showed"
    sleep 0.1
  done
}

case "${1:-} ${2:-}" in
  "mac prepare") exec "$root/scripts/exact-build.sh" debug exact-mac ;;
  "mac tree")
    start
    must '{"op":"layout"}'
    ;;
  "mac shot")
    : "${LAB_SHOT:?headless.sh: the PNG to write}"
    start
    must "$(jq -cn --arg path "$LAB_SHOT" '{op: "snapshot", path: $path}')"
    ;;
  "mac input")
    start
    for screen in board reader theme photos; do
      must "{\"op\":\"press\",\"testId\":\"nav-$screen\"}" >/dev/null
      until_laid_out "$([[ $screen == photos ]] && echo photo-grid || echo "title-$screen")"
    done
    must '{"op":"type","testId":"search-photos","text":"lake"}'
    ;;
  "phone input") cd "$app" && exec "$root/scripts/exact.sh" test app.test.contract --target ios ;;
  *) usage ;;
esac
