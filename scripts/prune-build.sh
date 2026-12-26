#!/usr/bin/env bash
# prune-build.sh [idle-minutes]: remove the build output of idle worktrees under .claude/worktrees, so live leads hold their
# source and not gigabytes of target/ each (dotfiles disk budget). Removed: target/ beside a Cargo.toml, an nsh.json or a
# .cargo/config.toml (arms/nsh, whose builds share one), .build/ beside a Package.swift, build/ beside a project.yml or a build.sh (the Expo arm), DerivedData/. The next build recreates them.
#
# A worktree is kept when any of its build dirs changed within the idle time (default 60), a process holds a file in one of
# them, or a build tool runs inside the worktree. Without a process list nothing is removed. The main checkout is never
# touched. LAB_PRUNE_ROOT (tests) replaces the worktrees directory.
set -euo pipefail

idle="${1:-60}"
[[ "$idle" =~ ^[0-9]+$ ]] || { echo "usage: prune-build.sh [idle-minutes]" >&2; exit 2; }

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="${LAB_PRUNE_ROOT:-$(dirname "$(git -C "$here" rev-parse --path-format=absolute --git-common-dir)")/.claude/worktrees}"
[[ -d "$root" ]] || { echo "prune-build: no $root"; exit 0; }
root="$(cd "$root" && pwd -P)"

# Command names (as lsof prints them) of what writes build output, or waits for a slot to do so.
tools='^(cargo|cargo-.*|rustc|clippy-driver|nsh|make|gmake|lockf|xcodebuild|xcodegen|swift|swift-.*|swiftc|SWBBuildService|XCBBuildService)$'

# The script and its own callers: a `make prune-build` in a worktree does not count as that worktree building.
own=" "
pid=$$
while [[ -n "$pid" ]] && (( pid > 1 )); do
  own+="$pid "
  pid="$(ps -o ppid= -p "$pid" | tr -d ' ')" || break
done

build_dirs() { # <worktree>: its build dirs, one per line
  local dir parent
  find "$1" \( -name node_modules -o -name .git \) -prune -o \
    -type d \( -name target -o -name .build -o -name build -o -name DerivedData \) -print -prune |
    while IFS= read -r dir; do
      parent="$(dirname "$dir")"
      case "${dir##*/}" in
        target) [[ -f "$parent/Cargo.toml" || -f "$parent/nsh.json" || -f "$parent/.cargo/config.toml" ]] || continue ;;
        .build) [[ -f "$parent/Package.swift" ]] || continue ;;
        build) [[ -f "$parent/project.yml" || -f "$parent/build.sh" ]] || continue ;;
      esac
      echo "$dir"
    done
}

# busy <worktree> <build dirs...>: a process holds a file under a build dir, or a build tool has its cwd in the worktree.
busy() {
  local wt="$1" open
  shift
  # lsof exits 1 for files it may not read; an empty list is what says it failed.
  open="$(lsof -w +c0 -Fpcfn 2>/dev/null || true)"
  [[ -n "$open" ]] || { echo "prune-build: lsof gave no process list, nothing removed" >&2; exit 1; }
  awk -v wt="$wt" -v dirs="$(printf '%s\t' "$@")" -v tools="$tools" -v own="$own" '
    BEGIN { n = split(dirs, d, "\t") }
    /^p/ { pid = substr($0, 2); next }
    /^c/ { cmd = substr($0, 2); next }
    /^f/ { fd = substr($0, 2); next }
    /^n/ {
      if (index(own, " " pid " ")) next
      name = substr($0, 2)
      if (fd == "cwd" && cmd ~ tools && index(name "/", wt "/") == 1) { found = 1 }
      for (i = 1; i <= n; i++) if (d[i] != "" && index(name "/", d[i] "/") == 1) found = 1
    }
    END { exit found ? 0 : 1 }
  ' <<<"$open"
}

removed=0
for wt in "$root"/*; do
  [[ -d "$wt" && ! -L "$wt" ]] || continue
  dirs=()
  while IFS= read -r dir; do dirs+=("$dir"); done < <(build_dirs "$wt")
  (( ${#dirs[@]} )) || continue
  # An unreadable tree prints an error, so it counts as changed and is kept.
  if (( idle > 0 )) && [[ -n "$(find "${dirs[@]}" -mmin "-$idle" -print -quit 2>&1)" ]]; then continue; fi
  if busy "$wt" "${dirs[@]}"; then continue; fi
  rm -rf -- "${dirs[@]}"
  removed=$((removed + ${#dirs[@]}))
  echo "prune-build: ${wt##*/}: removed ${#dirs[@]} build dir(s)"
done
echo "prune-build: $removed build dir(s) removed"
