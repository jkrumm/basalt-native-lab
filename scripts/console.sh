#!/usr/bin/env bash
# Rows that need the mini's unlocked console wait behind one Errand and then run back to back. The owner's unlock lasts
# only while their Screen Sharing session does (macOS locks the console again when it ends; an unlock at the mini's own
# keyboard stays), so the Errand asks them to stay until no row waits.
#   console.sh raise <issue number> <attempt> "<runs>" [minutes]   put the row on the waiting list and raise the Errand;
#                                                                 the factory joins it to the one already open
#   console.sh run <issue number> -- <command…>                    run it with the display held awake, then take the row off
#   console.sh list                                                the waiting rows
#   console.sh drop <issue number>                                 take a row off that will not run
# Never locks, unlocks or changes a lock setting. Exit 3: the console is not clear, the row stays on the list.
set -euo pipefail

rows="${LAB_CONSOLE_DIR:-$HOME/Library/Caches/basalt-lab/console-rows}" # per user: every worktree shares the screen
drive="${BASALT_LAB_HOME:-$HOME/BasaltLab}/bin/labdrive"

usage() { echo 'usage: console.sh raise <issue> <attempt> "<runs>" [minutes] | run <issue> -- <command…> | list | drop <issue>' >&2; exit 2; }
number() { [[ "${1:-}" =~ ^[0-9]+$ ]] || usage; }

mkdir -p "$rows"
find "$rows" -type f -mmin +1440 -delete # a row nobody ran for a day is abandoned

case "${1:-}" in
  raise)
    issue="${2:-}" attempt="${3:-}" runs="${4:-}" minutes="${5:-30}"
    number "$issue"; number "$attempt"; number "$minutes"
    [[ -n "$runs" ]] || usage
    why="$("$drive" preflight 2>&1 || true)"
    echo "$runs" >"$rows/$issue"
    # The command is what joins the Errands. The need key is new each time: the factory refuses a key it saw done in the
    # last 48 h, and the console locks more often than that.
    factory errand raise "$issue" --attempt "$attempt" --need hands --host macbook --cmd 'open vnc://mini' \
      --need-key "mini-console-$(date +%s)-$issue" \
      --summary "Unlock the mini's console and stay connected until every waiting test row runs." \
      --detail "First row on this Errand, issue $issue: $runs. All waiting rows: scripts/console.sh list in the lab checkout." \
      --tried "$why" --minutes "$minutes" \
      --why-you "labdrive needs the mini's console unlocked, which only you may do." \
      --step "Open Screen Sharing to the mini (vnc://mini), unlock the console and click away its dialogs." \
      --step "Stay connected, since ending the session locks the console again. An unlock at the mini's own keyboard stays." \
      --step "Disconnect once the mini notifies you that all waiting rows are done." \
      --done-when '"${BASALT_LAB_HOME:-$HOME/BasaltLab}/bin/labdrive" preflight' ||
      { rc=$?; rm -f "$rows/$issue"; exit "$rc"; } # no Errand, so nobody waits
    ;;
  run)
    issue="${2:-}"
    number "$issue"
    [[ "${3:-}" == -- && $# -gt 3 ]] || usage
    shift 3
    # An idle display turns off and locks the console, also while this row still waits for the Apple slot.
    caffeinate -d -w $$ </dev/null >/dev/null 2>&1 &
    [[ -e "$rows/$issue" ]] || echo "$*" >"$rows/$issue"
    touch "$rows/$issue" # the day the sweep gives a row starts over with its run
    "$drive" preflight || { echo "console.sh: not run, raise again: scripts/console.sh raise $issue <attempt> \"<runs>\"" >&2; exit 3; }
    rc=0
    "$@" || rc=$?
    if (( rc )) && ! "$drive" preflight; then
      echo "console.sh: the console closed during the run; raise again" >&2
      exit 3
    fi
    rm -f "$rows/$issue"
    if [[ -z "$(ls -A "$rows")" ]]; then
      osascript -e 'display notification "All waiting test rows are done. You can disconnect." with title "labdrive"' ||
        echo "console.sh: the notification failed, the owner has not been told" >&2
    fi
    exit "$rc"
    ;;
  list)
    for f in "$rows"/*; do
      [[ -e "$f" ]] || continue
      echo "issue ${f##*/}: $(cat "$f")"
    done
    ;;
  drop)
    number "${2:-}"
    rm -f "$rows/$2"
    ;;
  *) usage ;;
esac
