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
cp "$root/scripts/changed.sh" "$root/scripts/step.sh" "$root/scripts/lab-env.sh" "$root/scripts/target-seed.sh" "$repo/scripts/"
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
  rm -rf .git/lab-proven # a green stamp of an earlier case would decide this one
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
  rm -rf .git/lab-proven
  [[ "$(scripts/changed.sh "$1" -- echo ran)" != ran ]] || got=run
  [[ "$got" == "$3" ]] || fail "$1 on $2: $got, want $3"
  git checkout -q . && git clean -qfd -e node_modules
}
for part in delivery runner gate expo; do tested "$part" arms/swift/a.swift skip; done
# The Apple suites of the full gate: each app's own files run its suite alone, what both link runs both.
tested swift-mac arms/swift/LabMac/a.swift run
tested swift-mac arms/swift/LabMacTests/a.swift run
tested swift-mac arms/swift/LabPhone/a.swift skip
tested swift-phone arms/swift/LabPhone/a.swift run
tested swift-phone arms/swift/LabMac/a.swift skip
for part in swift-mac swift-phone; do
  for file in arms/swift/Packages/LabKit/a.swift core/ffi/src/lib.rs tokens/out/swift/a.swift arms/swift/project.yml; do tested "$part" "$file" run; done
done
for part in swift-mac swift-phone ffi labdrive tauri; do
  tested "$part" arms/rune/a.rs skip
  tested "$part" arms/expo/lab/a.tsx skip
done
# swift-lint reads these two besides the sources.
tested swift-mac arms/swift/.swift-format run
tested swift-mac arms/swift/arm-ios.toml run
tested ffi core/ffi/src/lib.rs run
tested expo arms/expo/lab/src/a.ts run
tested expo arms/expo/hello/package.json run
tested expo core/ffi/src/lib.rs run
tested ffi arms/swift/LabMac/a.swift skip
tested labdrive arms/expo/app/arm-ios.toml run
tested labdrive spec/scenarios/s01.json run
tested tauri arms/tauri/app/src/lib.rs run
tested tauri arms/tauri/web/src.ts skip
tested tauri-testability arms/tauri/wry/arm.toml run
tested tauri-testability arms/swift/a.swift skip
tested statics tokens/build.ts run
tested statics arms/expo/lab/a.tsx run
tested statics core/lib.rs skip
tested core-apple core/imageio/src/lib.rs run
# The Rune tests include both arm files, so an arm file alone runs them.
for file in arms/rune/arm.toml arms/rune/arm-ios.toml arms/rune/app/src/lib.rs core/lab-core/src/lib.rs dataset/reader/a.md; do tested rune "$file" run; done
tested rune arms/swift/a.swift skip
tested core-apple arms/tauri/web/src.ts skip
tested exact arms/exact/app/pages/board.contract run
tested exact tokens/out/themes.json run
tested exact arms/nsh/app/App.tsx skip
# `make check` and `make check-branch` wait for no hosted run and reach no local Apple suite; `make apple` reaches every one.
rules="$(make -pnq check 2>/dev/null || true)"
suites="gate-core-apple gate-ffi gate-swift-mac gate-swift-phone gate-labdrive gate-tauri gate-expo gate-rune gate-nsh"
for target in check check-branch; do
  needs=" $(sed -nE "s/^$target: //p" <<<"$rules" | xargs) "
  [[ "$needs" != *" gate-hosted "* ]] || fail "$target waits for the hosted runs"
  [[ "$needs" == *" gate-exact "* ]] || fail "$target does not reach gate-exact"
  for gate in $suites; do [[ "$needs" != *" $gate "* ]] || fail "$target builds $gate on this host"; done
done
needs=" $(sed -nE 's/^apple: //p' <<<"$rules" | xargs) "
for gate in $suites; do [[ "$needs" == *" $gate "* ]] || fail "apple does not reach $gate"; done

# The same content is not run twice once it was green; a red run, an edit and LAB_ALL run it.
again() { # <want> [VAR=value...]
  local want=$1 got=skip
  shift
  [[ "$(env X= "$@" scripts/changed.sh tauri -- echo ran)" != ran ]] || got=run
  [[ "$got" == "$want" ]] || fail "again: $got, want $want"
}
mkdir -p arms/tauri/app && echo one >arms/tauri/app/a.rs
if scripts/changed.sh tauri -- false; then fail "a red run is not red"; fi
if scripts/changed.sh tauri -- false; then fail "a red run left a stamp"; fi
again run
again skip
again run LAB_ALL=1
echo y >docs-only.md && again skip
echo two >arms/tauri/app/a.rs && again run && again skip
echo one >arms/tauri/app/a.rs && again skip
# a file that changes under the run proves nothing
scripts/changed.sh tauri -- sh -c 'echo three >arms/tauri/app/a.rs' && again run
[[ "$(scripts/changed.sh --key tauri)" == "$(scripts/changed.sh --key tauri)" ]] || fail "--key is not stable"
git checkout -q . && git clean -qfd -e node_modules
# Another part's list voids no stamp; this part's list does.
mkdir -p arms/tauri/app && echo four >arms/tauri/app/a.rs && again run
sed -i.bak 's|arms/nitro/app/ |&arms/other/ |' scripts/changed.sh && rm scripts/changed.sh.bak && again skip
sed -i.bak 's|arms/tauri/actions.json |&arms/other/ |' scripts/changed.sh && rm scripts/changed.sh.bak && again run
git checkout -q . && git clean -qfd -e node_modules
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
