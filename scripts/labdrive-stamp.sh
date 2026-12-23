#!/usr/bin/env bash
# The installed driver is one for all worktrees, so any tree's `make labdrive` replaces it. The build leaves a stamp in the
# bundle; a run says which commit built it and whether this tree's driver sources differ. It warns and never fails a run.
#   labdrive-stamp.sh write <file>     the stamp of this tree
#   labdrive-stamp.sh check [app]      one line on stderr about the installed bundle against this tree
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

# What the installed bundle is compiled from; tests and notes do not enter it.
source_hash() {
  local f
  (
    cd "$root"
    git ls-files --cached --others --exclude-standard -- harness/labdrive/Sources harness/labdrive/Fixtures/StallWindow \
      harness/labdrive/Package.swift harness/labdrive/Package.resolved harness/labdrive/Info.plist |
      LC_ALL=C sort | while IFS= read -r f; do
      [[ ! -f "$f" ]] || printf '%s %s\n' "$f" "$(git hash-object "$f")"
    done | git hash-object --stdin
  )
}

case "${1:-}" in
  write)
    out="${2:?usage: labdrive-stamp.sh write <file>}"
    commit="$(git -C "$root" rev-parse --short=12 HEAD)"
    [[ -z "$(git -C "$root" status --porcelain -- harness/labdrive)" ]] || commit="$commit+uncommitted"
    source="$(source_hash)"
    printf 'commit=%s\nsource=%s\n' "$commit" "$source" >"$out"
    ;;
  check)
    app="${2:-${BASALT_LAB_HOME:-$HOME/BasaltLab}/bin/labdrive.app}"
    stamp="$app/Contents/Resources/lab-build"
    [[ -d "$app" ]] || exit 0
    head="$(git -C "$root" rev-parse --short=12 HEAD 2>/dev/null)" || exit 0
    if [[ ! -f "$stamp" ]]; then
      echo "labdrive: WARNING the installed driver names no build commit (built by an older tree), this tree is $head: run make labdrive" >&2
      exit 0
    fi
    commit="$(sed -n 's/^commit=//p' "$stamp")"
    if [[ "$(sed -n 's/^source=//p' "$stamp")" == "$(source_hash)" ]]; then
      echo "labdrive: driver built from $commit, same sources as this tree" >&2
      exit 0
    fi
    age="not in this tree's history"
    if [[ "$commit" == "$head" ]]; then
      age="without this tree's uncommitted edits"
    elif git -C "$root" merge-base --is-ancestor "${commit%+uncommitted}" HEAD 2>/dev/null; then
      age="older than this tree"
    fi
    [[ "$commit" != *+uncommitted ]] || age="with uncommitted changes"
    echo "labdrive: WARNING driver built from $commit ($age) differs from harness/labdrive of this tree ($head): run make labdrive" >&2
    ;;
  *)
    echo "usage: labdrive-stamp.sh write <file> | check [app]" >&2
    exit 2
    ;;
esac
