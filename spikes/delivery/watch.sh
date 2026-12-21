#!/bin/sh
# watch.sh: runs on the MacBook, started by the LaunchAgent whenever ~/Inbox/mini/basalt-lab changes.
# A *.zip holding one .app replaces that app in ~/Applications/Basalt Lab/ (a running copy is quit and reopened).
# A file named REMOVE deletes the app, the agent, this script and the inbox folder, then unloads the agent.
# macOS /bin/sh (bash 3.2 semantics): no bashisms.
set -u
inbox="$HOME/Inbox/mini/basalt-lab"
apps="$HOME/Applications/Basalt Lab"
share="$HOME/Library/Application Support/Basalt Lab Delivery"
label=com.jkrumm.basaltlab.inbox-watch
plist="$HOME/Library/LaunchAgents/$label.plist"
log="$HOME/Library/Logs/basalt-lab-watch.log"

say() { printf '%s %s\n' "$(date '+%Y-%m-%dT%H:%M:%S')" "$*" >>"$log"; }

remove_all() {
  say "REMOVE marker: deleting app, agent, script, inbox"
  for app in "$apps"/*.app; do
    [ -d "$app" ] || continue
    pkill -x "$(basename "$app" .app | tr -d ' ')" 2>/dev/null || true
  done
  rm -rf "$apps" "$inbox" "$plist"
  say "removed; unloading the agent"
  rm -rf "$share"
  launchctl bootout "gui/$(id -u)/$label" 2>/dev/null || true
}

[ -e "$inbox/REMOVE" ] && { remove_all; exit 0; }

mkdir -p "$apps" "$share"
for zip in "$inbox"/*.zip; do
  [ -f "$zip" ] || continue
  # macbook-file put streams a tar: wait until the size stops changing and the archive reads.
  before=$(stat -f %z "$zip"); sleep 2; after=$(stat -f %z "$zip")
  [ "$before" = "$after" ] || { say "$(basename "$zip") still growing, next change retries"; continue; }
  unzip -tq "$zip" >/dev/null 2>&1 || { say "$(basename "$zip") is not a readable zip, left in place"; continue; }
  stage=$(mktemp -d "$share/stage.XXXXXX")
  ditto -x -k "$zip" "$stage"
  app=$(ls -d "$stage"/*.app 2>/dev/null | head -1)
  if [ -z "$app" ] || ! codesign --verify --deep --strict "$app" 2>>"$log"; then
    say "$(basename "$zip"): no .app or its signature does not verify, rejected"
    mkdir -p "$inbox/rejected"; mv "$zip" "$inbox/rejected/"; rm -rf "$stage"; continue
  fi
  name=$(basename "$app")
  proc=$(basename "$name" .app | tr -d ' ')
  was_running=0
  pkill -x "$proc" 2>/dev/null && was_running=1
  [ "$was_running" = 1 ] && sleep 1
  rm -rf "$apps/$name"
  mv "$app" "$apps/$name"
  [ "$was_running" = 1 ] && open "$apps/$name"
  version=$(defaults read "$apps/$name/Contents/Info" CFBundleShortVersionString 2>/dev/null)
  say "installed $name $version from $(basename "$zip") (was_running=$was_running)"
  rm -rf "$stage" "$zip"
done
exit 0
