#!/bin/sh
# install.sh: the one approved MacBook-side step. Copies the watcher into place, installs the LaunchAgent that runs it
# when ~/Inbox/mini/basalt-lab changes, and runs it once for the zip already there.
# Run as: cd ~/Inbox/mini/basalt-lab && shasum -a 256 -c SHA256SUMS && sh install.sh
set -eu
here=$(cd "$(dirname "$0")" && pwd)
share="$HOME/Library/Application Support/Basalt Lab Delivery"
label=com.jkrumm.basaltlab.inbox-watch
plist="$HOME/Library/LaunchAgents/$label.plist"

mkdir -p "$share" "$HOME/Applications/Basalt Lab" "$HOME/Library/LaunchAgents"
cp "$here/watch.sh" "$share/watch.sh"
chmod 755 "$share/watch.sh"
sed "s|@HOME@|$HOME|g" "$here/agent.plist.in" >"$plist"
plutil -lint "$plist" >/dev/null

launchctl bootout "gui/$(id -u)/$label" 2>/dev/null || true
sh "$share/watch.sh"
launchctl bootstrap "gui/$(id -u)" "$plist"
echo "installed: $(ls "$HOME/Applications/Basalt Lab")"
launchctl list | grep "$label" || echo "agent not listed"
