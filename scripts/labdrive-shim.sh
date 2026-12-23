#!/bin/sh
# Installed as $BASALT_LAB_HOME/bin/labdrive. Before a verb that drives an app, the checkout the run reads (--root, else the
# one around the working directory) compares its driver sources with the installed build.
case "${1:-}" in
  run | snap | campaign | selftest | session-check | a11y)
    root=""
    prev=""
    for word in "$@"; do
      [ "$prev" != --root ] || root="$word"
      prev="$word"
    done
    if [ -z "$root" ]; then
      root="$PWD"
      while [ "$root" != / ] && [ ! -d "$root/spec/scenarios" ]; do root="$(dirname "$root")"; done
    fi
    # LAB_DRIVER_CHECKED: the caller has printed the line already.
    if [ -z "${LAB_DRIVER_CHECKED:-}" ] && [ -x "$root/scripts/labdrive-stamp.sh" ]; then
      "$root/scripts/labdrive-stamp.sh" check "$(dirname "$0")/labdrive.app" || true
    fi
    ;;
esac
exec "$(dirname "$0")/labdrive.app/Contents/MacOS/labdrive" "$@"
