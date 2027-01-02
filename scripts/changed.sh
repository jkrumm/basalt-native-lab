#!/usr/bin/env bash
# changed.sh <part> -- <command...>: the path gate of the compiles and the slow tests. Runs the command when the branch or the working tree changes
# a file the part reads, against the merge base with origin/master (LAB_BASE names another ref, and then no stamp skips); else it says so in one line and exits 0. CI set,
# LAB_ALL set (`make check`), no origin/master or a git error run everything.
# A green run leaves a stamp named by the content of every file the part reads and the Apple toolchain (`lab-proven/` in the
# git dir all worktrees share, 7 days). The same content is not run twice: a rebase over work the part does not read, or a
# second check after an edit elsewhere, skips it. LAB_ALL and CI run it all the same.
# changed.sh --key <part>: that content's name alone, for a build that wants to know whether its output still stands.
set -euo pipefail

# changed.sh --need <part> -- <label...>: runs nothing. Where the part would run, prints the stamp a green run leaves ("-" where
# it cannot be named), for scripts/hosted.sh to touch once the hosted run is green; else says why not on stderr.
only_key="" only_need=""
if [[ "${1:-}" == --need ]]; then
  only_need=1
  shift
fi
if [[ "${1:-}" == --key ]]; then
  only_key=1
  shift
  set -- "${1:?usage: changed.sh --key <part>}" -- key
fi
part="${1:?usage: changed.sh <part> -- command...}"
shift 2
set -f # the list below holds patterns, never expanded against the tree

# The one list of what each part reads. A new path dependency, include_str!, build.rs
# input or file a test reads goes here. A path ending in / is a directory, a * matches any run of characters. Every part
# reads this script, every Rust one the toolchain pin.
# What stands between the two "lists:" lines is data, read per part: changed.sh itself counts for a part only when that part's
# own list here, or anything outside them but a comment, differs from the merge base. So a new part starts nothing else.
# It only assigns variables from "part" and reads nothing else of the script.
# lists: begin
all="rust-toolchain.toml .cargo/ scripts/changed.sh"
rust="$all scripts/lab-env.sh scripts/target-seed.sh"
# What the Swift package of the core is built from (mk/ffi.mk); both Swift apps link it and LabKit.
ffi="$rust core/ tokens/out/themes.json mk/ffi.mk scripts/apple-slot scripts/xcode-shim/"
swift="$ffi arms/nitro/testability/slim-sim.sh arms/swift/Packages/ arms/swift/project.yml arms/swift/.swift-format arms/swift/arm*.toml arms/swift/hello/ arms/swift/device.sh tokens/out/ dataset/manifest.json dataset/reader/ mk/swift.mk"
case "$part" in
  core | core-apple) # include_str! of themes.json (core/theme); tests read dataset/
    reads="$rust scripts/step.sh core/ tokens/out/themes.json dataset/ mk/core.mk mk/ci.mk" ;;
  exact-module) # arms/exact/modules/lab and what it compiles of the repo; tests read dataset/reader
    reads="$rust scripts/step.sh arms/exact/modules/ core/ tokens/Cargo.toml tokens/covers.rs tokens/out/themes.json dataset/Cargo.toml dataset/corpus.rs dataset/reader/ mk/exact.mk" ;;
  harness) # tests hash dataset/manifest.json
    reads="$rust scripts/step.sh harness/sampler/ dataset/manifest.json mk/harness.mk" ;;
  hello)
    reads="$rust spikes/hello-core/ mk/toolchain.mk" ;;
  web) # tests read dataset/reader
    reads="scripts/changed.sh scripts/step.sh arms/tauri/ tokens/ dataset/reader/ mk/tauri.mk" ;;
  statics) # the Expo arm's scripts and pins, the tokens' drift gate and tests
    reads="scripts/changed.sh scripts/step.sh arms/expo/ tokens/ mk/expo.mk mk/tokens.mk" ;;
  ffi) # core/ffi/swift, every method from Swift
    reads="$ffi" ;;
  swift-mac) # LabKit's tests and LabMacTests (ThemeTests reads tokens/out/themes.json)
    reads="$swift arms/swift/LabMac/ arms/swift/LabMacTests/ arms/swift/arm.toml" ;;
  swift-phone)
    reads="$swift arms/swift/LabPhone/ arms/swift/LabPhoneTests/" ;;
  swift-testability) # both apps in the test bundles of arms/swift/testability
    reads="$swift arms/swift/LabMac/ arms/swift/LabPhone/ arms/swift/testability/ arms/swift/arm.toml" ;;
  nsh) # what arm-nsh.yml's Mac job compiles and packages
    reads="$rust core/ tokens/out/ dataset/manifest.json dataset/reader/ arms/nsh/ mk/nsh.mk scripts/nsh*.sh docker/step-nsh/" ;;
  expo-testability) # the app's routes in jest; its core and native modules are mocked
    reads="scripts/changed.sh scripts/step.sh tokens/out/ arms/expo/testability/ arms/expo/lab/ mk/expo.mk" ;;
  labdrive) # its tests load every arm file, the scenarios and two docs
    reads="scripts/changed.sh scripts/apple-slot scripts/xcode-shim/ scripts/lab-env.sh harness/labdrive/ spec/ docs/SPEC.md arms/*/arm*.toml mk/harness.mk" ;;
  tauri-testability) # the built page in headless Chrome; reads the Board targets of both arm files
    reads="scripts/changed.sh arms/tauri/testability/ arms/tauri/web/ arms/tauri/cef/arm.toml arms/tauri/wry/arm.toml tokens/ mk/tauri.mk" ;;
  tauri) # the lab-tauri crate; include_str! of actions.json
    reads="$rust core/ tokens/out/themes.json arms/tauri/app/ arms/tauri/actions.json mk/tauri.mk" ;;
  expo) # the app imports the core's generated package and the tokens, and bundles the dataset's manifest and reader
    reads="$ffi scripts/step.sh tokens/out/ dataset/manifest.json dataset/reader/ arms/expo/lab/ arms/expo/hello/ arms/expo/build.sh mk/expo.mk" ;;
  nitro) # the app links the core's XCFramework and reads the tokens, and bundles the dataset's manifest and reader
    reads="$ffi scripts/step.sh tokens/out/ dataset/manifest.json dataset/reader/ arms/nitro/app/ arms/nitro/build.sh arms/nitro/testability/ mk/nitro.mk" ;;
  rune) # make rune-check, the Mac arm's clippy and tests; include_str! of both arm files, the reader test reads dataset/reader
    reads="$rust core/ tokens/out/themes.json dataset/manifest.json dataset/reader/ arms/rune/ mk/rune.mk scripts/rune-*.sh scripts/apple-slot scripts/xcode-shim/" ;;
  exact) # make exact-check (contracts, headless tests) and exact-swift-check (the twin's Swift, in an ordinary slot)
    reads="scripts/changed.sh scripts/apple-slot scripts/xcode-shim/ scripts/lab-env.sh scripts/arms.sh scripts/exact.sh scripts/exact-build.sh tokens/out/themes.json arms/exact/ mk/exact.mk" ;;
  exact-apple) # what arm-exact.yml compiles: the apps, their module and the core behind it
    reads="$all scripts/lab-env.sh scripts/apple-slot scripts/xcode-shim/ scripts/arms.sh scripts/exact.sh scripts/exact-build.sh core/ tokens/out/ tokens/Cargo.toml tokens/covers.rs dataset/manifest.json dataset/reader/ dataset/Cargo.toml dataset/corpus.rs arms/exact/ mk/exact.mk" ;;
  hosted) # scripts/hosted.test.sh
    reads="scripts/changed.sh scripts/hosted.sh scripts/hosted.test.sh mk/hosted.mk" ;;
  delivery) # scripts/deliver.test.sh reads the arm files
    reads="scripts/ arms/*/arm*.toml mk/deliver.mk" ;;
  runner) # harness/ios-runner/Scripts/runner.test.sh
    reads="scripts/ harness/ios-runner/ spec/scenarios/ mk/harness.mk" ;;
  seed) # scripts/target-seed.test.sh (make gate-seed): the include_ lines of the seeded workspaces
    reads="$rust scripts/target-seed.test.sh mk/seed.mk core/ arms/tauri/app/ arms/rune/" ;;
  gate) # scripts/changed.test.sh
    reads="scripts/changed.sh scripts/changed.test.sh scripts/step.sh scripts/lab-env.sh Makefile mk/" ;;
  lock) # scripts/apple-slot.test.sh
    reads="$all scripts/apple-slot scripts/apple-slot.test.sh scripts/xcode-shim/ scripts/lab-env.sh mk/toolchain.mk" ;;
  *)
    echo "changed.sh: unknown part '$part'" >&2
    exit 2 ;;
esac

# A part a hosted Mac runs also reads its workflow.
case "$part" in
  ffi | swift-*) reads="$reads .github/workflows/arm-swift.yml" ;;
  rune) reads="$reads .github/workflows/arm-rune.yml" ;;
  nsh) reads="$reads .github/workflows/arm-nsh.yml" ;;
  nitro) reads="$reads .github/workflows/arm-nitro.yml" ;;
  exact-apple) reads="$reads .github/workflows/arm-exact.yml" ;;
  expo) reads="$reads .github/workflows/expo.yml" ;;
  tauri) reads="$reads .github/workflows/tauri.yml" ;;
  core-apple | labdrive) reads="$reads .github/workflows/apple.yml" ;;
esac
# lists: end

# view <script text>: all of it that counts for the part, its list and the logic. Fails where that cannot be told: a script
# without the markers, or one that does not know the part. The parts "gate" and "hosted" test this script, so the whole of it
# counts for them.
view() {
  local lists listed
  [[ "$part" != gate && "$part" != hosted ]] || { printf '%s\n' "$1"; return; }
  lists="$(sed -n '/^# lists: begin$/,/^# lists: end$/p' <<<"$1")"
  [[ -n "$lists" ]] || return 1
  listed="$(reads="" && eval "$lists" >/dev/null 2>&1 && echo $reads)" || return 1
  [[ -n "$listed" ]] || return 1
  echo "$listed"
  sed -e '/^# lists: begin$/,/^# lists: end$/d' -e '/^[[:space:]]*#/d' -e '/^$/d' <<<"$1"
}

# Whether the change of this script since the merge base counts for the part; yes where that cannot be told.
script_counts() {
  local old new
  old="$(git show "$base:scripts/changed.sh" 2>/dev/null)" || return 0
  old="$(view "$old")" || return 0
  new="$(view "$(<scripts/changed.sh)")" || return 0
  [[ "$old" != "$new" ]]
}

# The stamp's path for the content of every file the part reads, staged, edited and new ones included; fails on a git error.
stamp() {
  local dir listed key
  dir="$(git rev-parse --path-format=absolute --git-common-dir)/lab-proven" || return 1
  # A pathspec reads the patterns above as this script does: a directory's prefix, a * across slashes.
  # shellcheck disable=SC2086 # a list of patterns
  listed="$(git -c core.quotePath=false ls-files --cached --others --exclude-standard -- $reads)" || return 1
  key="$({
    echo "$part ${*}"
    # This script by what counts of it for the part, so a new part voids no other stamp.
    view "$(<scripts/changed.sh)" || exit 1
    sw_vers -productVersion 2>/dev/null || true
    xcodebuild -version 2>/dev/null || true
    listed="$(sort -u <<<"$listed" | sed '\|^scripts/changed.sh$|d')"
    while IFS= read -r file; do
      if [[ -L "$file" ]]; then echo "$file link $(readlink "$file")"
      elif [[ -x "$file" ]]; then echo "$file x"
      elif [[ -f "$file" ]]; then echo "$file"
      else echo "$file gone"; fi
    done <<<"$listed"
    # one git for all of them; where a link points counts by content too
    while IFS= read -r file; do [[ ! -f "$file" ]] || printf '%s\n' "$file"; done <<<"$listed" | git hash-object --stdin-paths
  } | git hash-object --stdin)" || return 1
  echo "$dir/$part.$key"
}

# Runs the command; green on files that did not change meanwhile leaves the stamp.
run() {
  local before after
  if [[ -n "$only_need" ]]; then
    stamp "$@" 2>/dev/null || echo -
    exit 0
  fi
  before="$(stamp "$@" 2>/dev/null)" || exec "$@"
  "$@" || exit $?
  after="$(stamp "$@" 2>/dev/null)" || exit 0
  if [[ "$before" == "$after" ]]; then
    mkdir -p "${after%/*}" && : >"$after" || true
    find "${after%/*}" -type f -mtime +7 -delete 2>/dev/null || true
  fi
  exit 0
}

# In --need mode stdout is the answer alone.
say() { if [[ -n "$only_need" ]]; then echo "$1" >&2; else echo "$1"; fi; }

if [[ -n "$only_key" ]]; then
  key="$(stamp "$@")" || exit 1
  basename "$key"
  exit 0
fi

[[ -z "${CI:-}" && -z "${LAB_ALL:-}" ]] || run "$@"
base="$(git merge-base "${LAB_BASE:-origin/master}" HEAD 2>/dev/null)" || run "$@"
# --no-renames: a file moved out of a part still counts for it.
changed="$(git -c core.quotePath=false diff --name-only --no-renames "$base" &&
  git -c core.quotePath=false ls-files --others --exclude-standard)" || run "$@"

while IFS= read -r file; do
  for path in $reads; do
    [[ "$path" != */ ]] || path="$path*"
    # shellcheck disable=SC2053 # a pattern on purpose
    if [[ "$file" == $path ]]; then
      [[ "$file" != scripts/changed.sh ]] || script_counts || break
      if [[ -z "${LAB_BASE:-}" ]] && proven="$(stamp "$@" 2>/dev/null)" && [[ -f "$proven" ]]; then
        say "$part: skipped, green on this content before ($(basename "$proven"))"
        exit 0
      fi
      run "$@"
    fi
  done
done <<<"$changed"

say "$part: skipped, no change since ${LAB_BASE:-origin/master} in $reads"
