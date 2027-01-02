#!/usr/bin/env bash
# Hermetic: a temp repo with a bare origin, the real hosted.sh and changed.sh and a stub gh.
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
tmp="$(mktemp -d "${TMPDIR:-/tmp}/hosted-test.XXXXXX")"
trap 'rm -rf "$tmp"' EXIT
fail() { echo "hosted-test: $*" >&2; [[ ! -f "$tmp/out" ]] || cat "$tmp/out" >&2; exit 1; }

unset CI LAB_ALL
export HOME="$tmp/home" CALLS="$tmp/calls" GIT_CONFIG_NOSYSTEM=1 HOSTED_POLL=0 HOSTED_RETRY=0 HOSTED_REQUEUE=0 CONCLUSION=success
export PATH="$tmp/bin:$PATH"
mkdir -p "$HOME" "$tmp/bin"
cat >"$tmp/bin/gh" <<'STUB'
#!/bin/sh
echo "$*" >>"$CALLS"
case "$1 $2" in
  "run list") case "$*" in *--status*) ;; *) echo 7 ;; esac ;;
  "run view") echo "completed $CONCLUSION 1" ;;
esac
STUB
chmod +x "$tmp/bin/gh"

repo="$tmp/repo"
git init -q --bare "$tmp/origin.git"
git init -q "$repo"
mkdir -p "$repo/scripts" "$repo/arms/swift/LabMac" "$repo/docs"
cp "$root/scripts/changed.sh" "$root/scripts/hosted.sh" "$repo/scripts/"
cd "$repo"
commit() { git add -A && git -c user.name=t -c user.email=t@example.com commit -qm "$1"; }
commit base
git remote add origin "$tmp/origin.git"
git push -q origin HEAD:refs/heads/master
git fetch -q origin

hosted() { : >"$CALLS"; scripts/hosted.sh >"$tmp/out" 2>&1; }
started() { sed -nE 's/^workflow run ([a-z-]+)\.yml.*/\1/p' "$CALLS" | xargs; }
refs() { git ls-remote --heads origin 'hosted/*'; }

echo a >docs/a.md && commit docs
hosted || fail "a docs change is red"
[[ ! -s "$CALLS" ]] || fail "a docs change asked GitHub"
LAB_ALL=1 hosted || fail "a docs change under make check is red"
[[ ! -s "$CALLS" ]] || fail "make check started every hosted run"

echo a >arms/swift/LabMac/a.swift
if hosted; then fail "an uncommitted Apple change passed"; fi
[[ -z "$(started)" ]] || fail "an uncommitted change started a run"
commit swift

CONCLUSION=failure
if hosted; then fail "a red run passed"; fi
[[ -z "$(refs)" ]] || fail "a red run left its ref"
CONCLUSION=success
hosted || fail "a green run is red"
[[ "$(started)" == arm-swift ]] || fail "a Mac app change started '$(started)', want arm-swift once"
[[ -z "$(refs)" ]] || fail "a green run left its ref"
hosted || fail "proven content is red"
[[ ! -s "$CALLS" ]] || fail "proven content was built again"
# One red workflow keeps the greens of the others: only the red one starts again.
mkdir -p arms/rune && echo a >arms/rune/a.rs && echo b >>arms/swift/LabMac/a.swift && commit both
cp "$tmp/bin/gh" "$tmp/gh.all"
sed -i.bak 's/"run view") .*/"run view") [ "$3" = 8 ] \&\& echo "completed failure 2" || echo "completed success 1" ;;/' "$tmp/bin/gh"
sed -i.bak 's/\*) echo 7 ;; esac ;;/*arm-rune*) echo 8 ;; *) echo 7 ;; esac ;;/' "$tmp/bin/gh"
if hosted; then fail "one red of two passed"; fi
cp "$tmp/gh.all" "$tmp/bin/gh"
hosted || fail "the rerun is red"
[[ "$(started)" == arm-rune ]] || fail "after one red, '$(started)' started, want arm-rune alone"
# --since, which full.yml asks: one arm's change names one workflow, a proven stamp does not hide it, an unknown ref all.
since() { : >"$CALLS"; scripts/hosted.sh --since "$1" 2>"$tmp/out" | xargs; }
[[ "$(since HEAD)" == "" ]] || fail "nothing changed, and '$(since HEAD)' would run"
[[ "$(since HEAD~1)" == "arm-swift arm-rune" ]] || fail "since HEAD~1: '$(since HEAD~1)'"
echo c >>arms/rune/a.rs && commit rune
[[ "$(since HEAD~1)" == arm-rune ]] || fail "a Rune change names '$(since HEAD~1)', want arm-rune alone"
[[ ! -s "$CALLS" ]] || fail "--since asked GitHub"
all="arm-swift arm-rune arm-nsh arm-nitro arm-exact expo tauri apple"
[[ "$(since origin/green)" == "$all" ]] || fail "an unknown ref names '$(since origin/green)', want every workflow"
# A change of changed.sh counts for a part by that part's own list, and for every part by the logic around the lists.
base() { git push -q -f origin HEAD:refs/heads/master && git fetch -q origin; }
change() { sed -i.bak "$1" scripts/changed.sh && rm scripts/changed.sh.bak && rm -rf .git/lab-proven; }
base
change 's|^  hosted) # scripts/hosted.test.sh$|  extra) reads="$rust arms/extra/" ;;\n&|'
mkdir -p arms/extra && echo a >arms/extra/a.rs && commit part
hosted || fail "a new part is red"
[[ ! -s "$CALLS" ]] || fail "a new part started '$(started)'"
change 's|^# changed.sh <part> .*|# reworded|'
commit comment
hosted || fail "a comment is red"
[[ ! -s "$CALLS" ]] || fail "a comment started '$(started)'"
change 's|arms/nitro/app/ |&arms/extra/ |'
commit nitro-list
hosted || fail "the nitro list is red"
[[ "$(started)" == arm-nitro ]] || fail "the nitro list started '$(started)', want arm-nitro"
change 's|^set -euo pipefail$|&\n:|'
commit logic
hosted || fail "the logic is red"
every="arm-swift arm-rune arm-nsh arm-nitro arm-exact expo tauri apple"
[[ "$(started)" == "$every" ]] || fail "the logic started '$(started)', want '$every'"
# Where the old script cannot answer, the part runs.
change '/^# lists: begin$/d'
commit unmarked && base
change 's|^  hosted) # scripts/hosted.test.sh$|  more) reads="arms/extra/" ;;\n&|'
commit more
hosted || fail "an unmarked base is red"
[[ "$(started)" == "$every" ]] || fail "an unmarked base started '$(started)', want '$every'"
echo "hosted-test: ok"
