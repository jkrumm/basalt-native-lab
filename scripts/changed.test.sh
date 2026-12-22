#!/usr/bin/env bash
# Hermetic: a temp repo with the real Makefile and mk/, and stub cargo, factory and bun that record what ran.
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
tmp="$(mktemp -d "${TMPDIR:-/tmp}/changed-test.XXXXXX")"
trap 'rm -rf "$tmp"' EXIT
fail() { echo "changed-test: $*" >&2; exit 1; }

# Nothing of the outer run decides here: not CI, not `make check`'s LAB_ALL, not the outer make's flags.
unset CI LAB_ALL MAKEFLAGS MFLAGS MAKELEVEL
export HOME="$tmp/home" CALLS="$tmp/calls" GIT_CONFIG_NOSYSTEM=1
# scripts/lab-env.sh puts $HOME/.cargo/bin first, so the stubs win there too.
export PATH="$HOME/.cargo/bin:$PATH"
mkdir -p "$HOME/.cargo/bin"
printf '#!/bin/sh\necho "cargo $(basename "$PWD") $*" >>"$CALLS"\n' >"$HOME/.cargo/bin/cargo"
printf '#!/bin/sh\nwhile [ "$1" != -- ]; do shift; done\nshift\nexec "$@"\n' >"$HOME/.cargo/bin/factory"
printf '#!/bin/sh\necho "bun $*" >>"$CALLS"\n' >"$HOME/.cargo/bin/bun"
chmod +x "$HOME"/.cargo/bin/*

repo="$tmp/repo"
mkdir -p "$repo/scripts" "$repo/core" "$repo/harness/sampler" "$repo/arms/swift" "$repo/arms/tauri/web/node_modules/.bin"
cp -R "$root/Makefile" "$root/mk" "$repo/"
cp "$root/scripts/changed.sh" "$root/scripts/lab-env.sh" "$repo/scripts/"
printf '#!/bin/sh\n' >"$repo/arms/tauri/web/node_modules/.bin/basalt-ui"
chmod +x "$repo/arms/tauri/web/node_modules/.bin/basalt-ui"
echo pin >"$repo/rust-toolchain.toml"
# Tracked, so that `git clean` between cases keeps the directories the recipes enter.
touch "$repo/core/.keep" "$repo/harness/sampler/.keep" "$repo/arms/tauri/web/.keep"
cd "$repo"
git init -q
git add -A
git -c user.name=t -c user.email=t@example.com commit -qm base
git update-ref refs/remotes/origin/master HEAD

# ran: the parts that reached their compiler (or the web check), sorted, on one line.
ran() {
  : >"$CALLS"
  env "$@" make --no-print-directory gate-hello gate-core gate-harness gate-web >"$tmp/out" 2>&1 || fail "make: $(cat "$tmp/out")"
  sed -nE -e 's/^cargo core (clippy|nextest).*/core/p' -e 's/^cargo sampler (clippy|nextest).*/harness/p' \
    -e 's/^cargo .*spikes\/hello-core.*/hello/p' -e 's/^bun run check$/web/p' "$CALLS" | sort -u | xargs
}
# check <case> <want> <file to change> [VAR=value...]
check() {
  local name=$1 want=$2 file=$3 got
  shift 3
  mkdir -p "$(dirname "$file")"
  echo "$name" >>"$file"
  got="$(ran X= "$@")"
  [[ "$got" == "$want" ]] || fail "$name: ran '$got', want '$want'"
  git checkout -q . && git clean -qfd -e node_modules
}

check swift-only "" arms/swift/a.swift
[[ "$(grep -c ': skipped, no change' "$tmp/out")" == 4 ]] || fail "a skipped part does not say so: $(cat "$tmp/out")"
[[ ! -s "$CALLS" ]] || fail "swift-only still called: $(cat "$CALLS")"
# Every compile of the lead tier is behind a gate: its dry run on this change names none.
mkdir -p arms/swift && echo x >arms/swift/a.swift
# (A dry run still runs the gate lines, for their $(MAKE): they skip, and their echo is not a compile.)
if make -n check-fast 2>/dev/null | grep -v '^scripts/changed.sh ' | grep -E 'cargo (build|check|clippy|test|nextest|run)'; then
  fail "check-fast compiles outside the gate"
fi
git clean -qfd -e node_modules

check core "core" core/lib.rs
check sampler "harness" harness/sampler/main.rs
check themes "core web" tokens/out/themes.json
check web "web" arms/tauri/web/src.ts
check toolchain "core harness hello" rust-toolchain.toml
check ci "core harness hello web" arms/swift/a.swift CI=true
check full "core harness hello web" arms/swift/a.swift LAB_ALL=1

# The slow script tests sit behind the same gate. want: run or skip.
tested() { # <part> <file> <want>
  local got=skip
  mkdir -p "$(dirname "$2")"
  echo x >>"$2"
  [[ "$(scripts/changed.sh "$1" -- echo ran)" != ran ]] || got=run
  [[ "$got" == "$3" ]] || fail "$1 on $2: $got, want $3"
  git checkout -q . && git clean -qfd -e node_modules
}
for part in delivery runner gate; do tested "$part" arms/swift/a.swift skip; done
tested delivery arms/swift/arm-ios.toml run
tested delivery arms/tauri/cef/arm.toml run
tested delivery scripts/deploy.sh run
tested runner spec/scenarios/s01.json run
tested gate mk/new.mk run

# A committed change counts too, and a move out of a part counts for that part.
echo v1 >core/moved.rs
git add -A && git -c user.name=t -c user.email=t@example.com commit -qm core
[[ "$(ran X=)" == core ]] || fail "a committed core change was skipped"
git update-ref refs/remotes/origin/master HEAD
mkdir -p arms/swift && git mv core/moved.rs arms/swift/moved.rs
[[ "$(ran X=)" == core ]] || fail "a file moved out of core was skipped"
git reset -q --hard

git update-ref -d refs/remotes/origin/master
[[ "$(ran X=)" == "core harness hello web" ]] || fail "without origin/master not everything ran"
echo "changed-test: ok"
