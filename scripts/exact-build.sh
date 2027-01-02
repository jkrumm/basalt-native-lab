#!/usr/bin/env bash
# exact-build.sh release|debug|unsigned|sim|device|check|swift <arm id>: an app of the Exact arm (arms/exact), built by the pinned CLI
# (scripts/exact.sh). A `-hello` id is the floor twin: arms/exact/app with the files of arms/exact/twin laid over it, which
# empty the pages and replace the core by a Swift stub. It is put together in arms/exact/twin/.exact/hello.
#   release   the Mac app at app_path, optimized and ad-hoc signed; delivery stamps and signs it
#   debug     the Mac app as `exact dev` builds it, in .exact/build/macos of the app folder ([kpi_build], testability)
#   unsigned  the iPhone app at app_path, optimized and unsigned
#   sim       the iPhone app for the simulator, in simulator/ beside app_path
#   device    the iPhone app at app_path, stamped with LAB_VERSION and LAB_SHA and development signed
#   check     `exact check` for both targets, no slot and no Xcode
#   swift     compile the app's Swift modules and run modules/lab/tests (`exact module test lab`): the twin's stub
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
root="$PWD"
usage() { echo "usage: scripts/exact-build.sh release|debug|unsigned|sim|device|check|swift <arm id>" >&2; exit 2; }
[[ $# == 2 ]] || usage
verb="$1" arm="$2"
app="$(scripts/arms.sh app "$arm")"
id="$(scripts/arms.sh bundle "$arm")"
exact="$root/scripts/exact.sh"

dir="$root/arms/exact/app"
if [[ "$arm" == *-hello ]]; then
  dir="$root/arms/exact/twin/.exact/hello"
  mkdir -p "$dir"
  # --checksum: a file that did not change keeps its date, so the build stays incremental.
  rsync -a --checksum --delete --exclude /.exact --exclude /app.test.contract --exclude /modules/lab \
    --exclude /components/empty-page.contract --exclude /app.json --exclude /pages arms/exact/app/ "$dir/"
  rsync -a --checksum --exclude /.exact arms/exact/twin/ "$dir/"
fi

# Every build but debug compiles Exact's release profile: single rustc processes of 2 to 3 GiB (the fat LTO link, core-plan
# and its build script), so one cargo job, else they run side by side at 4.5 to 6 GiB. Set over an outer apple-slot's number;
# Uncapped with APPLE_JOBS=0 (kpi-build, build seconds are a lab figure) and on CI, whose hosted Mac builds cold under a job
# time limit and is not the host whose memory this protects.
case "$verb" in
  release | unsigned | sim | device) [[ "${APPLE_JOBS:-}" == 0 || -n "${CI:-}" ]] || export CARGO_BUILD_JOBS=1 ;;
esac

# From the app's folder, where exact.sh puts the module into the app.
in_app() { # <exact.sh args..>
  scripts/apple-slot --build sh -c 'cd "$1" && shift && exec "$@"' sh "$dir" "$exact" "$@"
}

# The CLI builds debug and release at the same path.
mac() { in_app build macos "$@"; } # [flags..]

place() { # <built .app> <destination .app>
  rm -rf "$2"
  mkdir -p "$(dirname "$2")"
  cp -R "$1" "$2"
}

# The CLI stamps iPhone apps on a prebuilt host, which holds no Swift module. Exact's Apple tool links the whole app from the
# checkout, as toolchain/mobile_worker.py does for a store; its product lies in that checkout, one per build.
phone() { # <device|simulator> <destination .app>
  local receipt bundle
  receipt="$(in_app apple-tool build "$1" --app "$dir/app.contract" core)" || { printf '%s\n' "$receipt" >&2; exit 1; }
  bundle="$(sed -n '/^{/p' <<<"$receipt" | jq -er .result.bundle)"
  place "$bundle" "$2"
}

# Runs inside the Apple slot. Without the App Group where the arm reads no photos or its file holds a `hold`: until the group
# is ticked in the developer portal, no profile carries it.
sign_phone() {
  # shellcheck source=lab-env.sh
  source scripts/lab-env.sh
  # shellcheck source=lab-device.sh
  source scripts/lab-device.sh
  local group=group.com.jkrumm.basaltlab
  [[ "$arm" != *-hello && -z "$(scripts/arms.sh field "$arm" hold)" ]] || group=""
  sign_with_stub "$id" "$app" "$group"
}

case "$verb" in
  release)
    mac --release
    built="$dir/.exact/build/macos/$(basename "$app")"
    place "$built" "$app"
    rm -rf "$built" # else the testability commands take it for the debug build
    ;;
  debug) mac ;;
  unsigned) phone device "$app" ;;
  sim) phone simulator "$(dirname "$app")/simulator/$(basename "$app")" ;;
  device)
    : "${LAB_VERSION:?exact-build: LAB_VERSION is not set}" "${LAB_SHA:?exact-build: LAB_SHA is not set}"
    phone device "$app"
    plutil -replace CFBundleShortVersionString -string "$LAB_VERSION" "$app/Info.plist"
    plutil -replace LabSha -string "$LAB_SHA" "$app/Info.plist"
    scripts/apple-slot scripts/exact-build.sh _sign "$arm"
    ;;
  _sign) sign_phone ;;
  swift)
    [[ "$arm" == *-hello ]] || { echo "exact-build: only the twin's lab module is Swift" >&2; exit 2; }
    in_app module test lab
    ;;
  check) for target in macos ios; do (cd "$dir" && "$exact" check "$target"); done ;;
  *) usage ;;
esac
