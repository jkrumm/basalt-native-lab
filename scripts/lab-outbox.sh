# shellcheck shell=bash
# Sourced by mac-deploy.sh and lab-verify.sh: the outbox of built Mac arms that wait for the MacBook, and the last
# installed.json read from it. Both live outside the checkout, in $XDG_STATE_HOME/basalt-lab (default ~/.local/state).
# outbox/app-<key>-<version>.zip + .sha256 (what goes to the MacBook, sidecar written last) + .labsha (stays here).
LAB_STATE="${XDG_STATE_HOME:-$HOME/.local/state}/basalt-lab"
OUTBOX="$LAB_STATE/outbox"
SEEN_JSON="$LAB_STATE/installed.json"

# outbox_holds <key> <version>: a complete entry of this arm at this version waits.
outbox_holds() {
  [[ -f "$OUTBOX/app-$1-$2.zip" && -f "$OUTBOX/app-$1-$2.zip.sha256" ]]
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
