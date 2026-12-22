#!/usr/bin/env bash
# outbox-setup.sh [teardown]   make outbox-setup: install and load the LaunchAgent that flushes the delivery outbox
#                              every 600 s. It always points at the main checkout, also when run from a worktree.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
repo="$(dirname "$(git -C "$here" rev-parse --path-format=absolute --git-common-dir)")"
label=com.jkrumm.basalt-native-lab-outbox
plist="$HOME/Library/LaunchAgents/$label.plist"
domain="gui/$(id -u)"

launchctl bootout "$domain/$label" 2>/dev/null || true
if [[ "${1:-}" == teardown ]]; then
  rm -f "$plist"
  echo "outbox: $label removed"
  exit 0
fi
[[ -x "$repo/scripts/mac-deploy.sh" ]] || { echo "outbox-setup: no scripts/mac-deploy.sh in $repo" >&2; exit 1; }
bun_dir="$(dirname "$(command -v bun)")"
sed -e "s|__HOME__|$HOME|g" -e "s|__REPO_DIR__|$repo|g" -e "s|__BUN_DIR__|$bun_dir|g" "$repo/scripts/$label.plist.template" >"$plist"
plutil -lint "$plist" >/dev/null
# bootout returns before the job is gone: the first bootstrap after it can fail.
for _ in 1 2 3 4 5; do
  if launchctl bootstrap "$domain" "$plist" 2>/dev/null; then
    echo "outbox: $label loaded from $repo"
    exit 0
  fi
  sleep 1
done
launchctl bootstrap "$domain" "$plist"
