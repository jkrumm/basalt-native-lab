#!/usr/bin/env bash
# prune-build.sh [idle-minutes]: remove idle build output from the main checkout and the worktrees under .claude/worktrees,
# so each holds its source and not gigabytes of target/ (dotfiles disk budget). Removed: target/ beside a Cargo.toml, an nsh.json or a
# .cargo/config.toml (arms/nsh, whose builds share one), .build/ beside a Package.swift, build/ beside a project.yml or a build.sh (the Expo arm), .exact/ beside an app.json, DerivedData/. The next build recreates them.
# Also the cargo output of the shared Exact checkouts (BASALT_LAB_HOME/exact, scripts/exact.sh): everything in their target/
# but lab/, which holds the installed CLI, and the cache/ beside them. One idle checkout at a time; a campaign hold anywhere keeps all.
#
# A checkout is kept whole while a campaign holds it (.campaign-hold, up to 7 days).
# A worktree is kept when any of its build dirs changed within the idle time (default 60), a process holds a file in one of
# them, or a build tool runs inside the worktree. In the main checkout each build dir is judged on its own (a deploy rebuilds
# only the arms that changed), and a build tool running in it, outside the worktrees, keeps them all. Without a process list
# nothing is removed. In the main checkout the packaged apps the arm files name (app_path, and a target/debug/ binary a
# command runs) stay: a campaign builds them and launches them hours later. An arm file without a readable app_path leaves the
# main checkout's build output alone. LAB_PRUNE_ROOT (tests) replaces the worktrees directory, and the main checkout is then only the one
# LAB_PRUNE_MAIN names, and the Exact home the one LAB_PRUNE_EXACT names.
set -euo pipefail

idle="${1:-60}"
[[ "$idle" =~ ^[0-9]+$ ]] || { echo "usage: prune-build.sh [idle-minutes]" >&2; exit 2; }

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [[ -n "${LAB_PRUNE_ROOT:-}" ]]; then
  root="$LAB_PRUNE_ROOT" main="${LAB_PRUNE_MAIN:-}" exact="${LAB_PRUNE_EXACT:-}"
else
  main="$(dirname "$(git -C "$here" rev-parse --path-format=absolute --git-common-dir)")"
  root="$main/.claude/worktrees"
  exact="${BASALT_LAB_HOME:-$HOME/BasaltLab}/exact"
fi
[[ ! -d "$root" ]] || root="$(cd "$root" && pwd -P)"
[[ -z "$main" ]] || main="$(cd "$main" && pwd -P)"
[[ ! -d "$exact" ]] || exact="$(cd "$exact" && pwd -P)"

# Command names (as lsof prints them) of what writes build output, or waits for a slot to do so.
tools='^(cargo|cargo-.*|rustc|clippy-driver|nsh|exact|exact-apple-tool|make|gmake|lockf|xcodebuild|xcodegen|swift|swift-.*|swiftc|SWBBuildService|XCBBuildService)$'

# The script and its own callers: a `make prune-build` in a worktree does not count as that worktree building.
own=" "
pid=$$
while [[ -n "$pid" ]] && (( pid > 1 )); do
  own+="$pid "
  pid="$(ps -o ppid= -p "$pid" | tr -d ' ')" || break
done

build_dirs() { # <checkout>: its build dirs, one per line; the worktrees inside the main checkout are not its own
  local dir parent
  find "$1" \( -name node_modules -o -name .git -o -name .claude \) -prune -o \
    -type d \( -name target -o -name .build -o -name build -o -name .exact -o -name DerivedData \) -print -prune |
    while IFS= read -r dir; do
      parent="$(dirname "$dir")"
      case "${dir##*/}" in
        target) [[ -f "$parent/Cargo.toml" || -f "$parent/nsh.json" || -f "$parent/.cargo/config.toml" ]] || continue ;;
        .build) [[ -f "$parent/Package.swift" ]] || continue ;;
        .exact) [[ -f "$parent/app.json" ]] || continue ;;
        build) [[ -f "$parent/project.yml" || -f "$parent/build.sh" ]] || continue ;;
      esac
      echo "$dir"
    done
}

# busy <checkout> <excluded dir|""> <build dirs...>: a process holds a file under a build dir, or a build tool has its cwd in
# the checkout outside the excluded dir.
busy() {
  local wt="$1" skip="$2" open
  shift 2
  # lsof exits 1 for files it may not read; an empty list is what says it failed.
  open="$(lsof -w +c0 -Fpcfn 2>/dev/null || true)"
  [[ -n "$open" ]] || { echo "prune-build: lsof gave no process list, nothing removed" >&2; exit 1; }
  awk -v wt="$wt" -v skip="$skip" -v dirs="$(printf '%s\t' "$@")" -v tools="$tools" -v own="$own" '
    BEGIN { n = split(dirs, d, "\t") }
    /^p/ { pid = substr($0, 2); next }
    /^c/ { cmd = substr($0, 2); next }
    /^f/ { fd = substr($0, 2); next }
    /^n/ {
      if (index(own, " " pid " ")) next
      name = substr($0, 2)
      if (fd == "cwd" && cmd ~ tools && index(name "/", wt "/") == 1 && (skip == "" || index(name "/", skip "/") != 1)) { found = 1 }
      for (i = 1; i <= n; i++) if (d[i] != "" && index(name "/", d[i] "/") == 1) found = 1
    }
    END { exit found ? 0 : 1 }
  ' <<<"$open"
}

# changed <build dirs...>: one of them changed within the idle time. An unreadable tree prints an error, so it counts as changed
# and is kept.
changed() { (( idle > 0 )) && [[ -n "$(find "$@" -mmin "-$idle" -print -quit 2>&1)" ]]; }

# held <checkout>: a campaign runs there (campaign.sh). Its verbs are hours apart and each needs what the earlier ones built; a
# hold a week old is abandoned. A hold whose age cannot be read prints an error, so it counts.
held() { [[ -e "$1/.campaign-hold" && -n "$(find "$1/.campaign-hold" -mmin -10080 2>&1)" ]]; }

# keep_paths: what the main checkout's arm files launch, one absolute path per line.
keep_paths() {
  local file app
  shopt -s nullglob
  local files=("$main"/arms/*/arm*.toml "$main"/arms/*/*/arm*.toml)
  shopt -u nullglob
  (( ${#files[@]} )) || { echo "prune-build: no arm files in $main/arms" >&2; return 1; }
  for file in "${files[@]}"; do
    app="$(sed -nE 's/^app_path[[:space:]]*=[[:space:]]*"([^"]+)".*/\1/p' "$file")" || return 1
    [[ -n "$app" ]] || { echo "prune-build: no app_path in $file" >&2; return 1; }
    echo "$main/$app"
    { grep -oE "arms/[^ \"']*/target/debug/[^ \"']+" "$file" || [[ $? == 1 ]]; } | sed "s|^|$main/|"
  done
}

# trim <dir>: remove what lies in it except the kept paths, and print how many entries went.
trim() {
  local entry kept=$'\n'"$keep"$'\n' gone=0
  for entry in "$1"/* "$1"/.[!.]* "$1"/..?*; do
    [[ -e "$entry" || -L "$entry" ]] || continue
    if [[ "$kept" == *$'\n'"$entry"$'\n'* ]]; then continue; fi
    if [[ -d "$entry" && ! -L "$entry" && "$kept" == *$'\n'"$entry"/* ]]; then
      gone=$((gone + $(trim "$entry")))
    else
      rm -rf -- "$entry"
      gone=$((gone + 1))
    fi
  done
  echo "$gone"
}

removed=0
for wt in "$root"/*; do
  [[ -d "$wt" && ! -L "$wt" ]] || continue
  dirs=()
  while IFS= read -r dir; do dirs+=("$dir"); done < <(build_dirs "$wt")
  (( ${#dirs[@]} )) || continue
  if held "$wt"; then continue; fi
  if changed "${dirs[@]}"; then continue; fi
  if busy "$wt" "" "${dirs[@]}"; then continue; fi
  rm -rf -- "${dirs[@]}"
  removed=$((removed + ${#dirs[@]}))
  echo "prune-build: ${wt##*/}: removed ${#dirs[@]} build dir(s)"
done
failed=0
if [[ -n "$main" ]] && ! held "$main"; then
  if keep="$(keep_paths)"; then
    while IFS= read -r dir; do
      if changed "$dir" || busy "$main" "$root" "$dir"; then continue; fi
      if [[ $'\n'"$keep" != *$'\n'"$dir"/* ]]; then
        rm -rf -- "$dir"
        removed=$((removed + 1))
        echo "prune-build: main checkout: removed ${dir#"$main"/}"
        continue
      fi
      gone="$(trim "$dir")"
      (( gone == 0 )) || echo "prune-build: main checkout: trimmed ${dir#"$main"/} to its apps ($gone entries)"
    done < <(build_dirs "$main")
  else
    echo "prune-build: main checkout left alone" >&2
    failed=1
  fi
fi
# A running exact CLI holds its own file under target/lab, which stays but counts as the checkout in use.
campaign=0
for wt in ${main:+"$main"} "$root"/*; do
  if held "$wt"; then campaign=1; fi
done
if [[ -d "$exact" ]] && (( !campaign )); then
  for checkout in "$exact"/*; do
    [[ -d "$checkout/target" ]] || continue
    dirs=()
    for dir in "$checkout"/target/*; do
      [[ -d "$dir" && "${dir##*/}" != lab ]] && dirs+=("$dir")
    done
    (( ${#dirs[@]} )) || continue
    if changed "${dirs[@]}"; then continue; fi
    if busy "$checkout" "" "${dirs[@]}" "$checkout/target/lab"; then continue; fi
    rm -rf -- "${dirs[@]}"
    removed=$((removed + ${#dirs[@]}))
    echo "prune-build: Exact checkout ${checkout##*/}: removed ${#dirs[@]} build dir(s)"
  done
  if [[ -d "$exact/cache" ]] && ! changed "$exact/cache" && ! busy "$exact" "" "$exact/cache"; then
    rm -rf -- "$exact/cache"
    removed=$((removed + 1))
    echo "prune-build: removed the Exact cache"
  fi
fi
echo "prune-build: $removed build dir(s) removed"
exit "$failed"
