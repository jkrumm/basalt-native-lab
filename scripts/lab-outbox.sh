# shellcheck shell=bash
# Sourced by mac-deploy.sh and lab-verify.sh: the outbox of built Mac arms that wait for the MacBook, and the last
# installed.json read from it. Both live outside the checkout, in $XDG_STATE_HOME/basalt-lab (default ~/.local/state).
# outbox/app-<key>-<version>.zip + .sha256 (what goes to the MacBook, sidecar written last) + .labsha (stays here).
LAB_STATE="${XDG_STATE_HOME:-$HOME/.local/state}/basalt-lab"
OUTBOX="$LAB_STATE/outbox"
SEEN_JSON="$LAB_STATE/installed.json"
MACBOOK_AWAY=69   # macbook-file's exit for a MacBook that does not answer
MACBOOK_DENIED=77 # ssh reached the MacBook and the login failed: a broken key or host key, never pending

# macbook <args>: macbook-file, which reports every ssh failure as $MACBOOK_AWAY. A refused
# login is $MACBOOK_DENIED instead, told apart by what ssh wrote to stderr.
macbook() {
  local err rc=0
  err="$(mktemp "${TMPDIR:-/tmp}/lab-ssh.XXXXXX")"
  macbook-file "$@" 2>"$err" || rc=$?
  cat "$err" >&2
  if (( rc == MACBOOK_AWAY )) && grep -Eq 'Permission denied \(|Host key verification failed|Too many authentication failures' "$err"; then
    echo "macbook: ssh login failed: the MacBook answers but refuses this key or its host key does not match" >&2
    rc=$MACBOOK_DENIED
  fi
  rm -f "$err"
  return "$rc"
}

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
