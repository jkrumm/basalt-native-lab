#!/usr/bin/env bash
# owner-kit.sh [--dir out]   make deploy-kit: harness/owner with the built labdrive and sampler, the scenarios and arm files,
#                            as tool-owner-kit-<version>.zip to the MacBook (~/BasaltLab/bin/owner-kit/current).
#                            CAMPAIGN=c is offered as the default in the start window. --dir assembles the kit and stops.
#                            After the kit it pushes tool-lab-<version>.zip (the release `lab` and dataset/manifest.json),
#                            from which the MacBook's installer fetches and verifies the dataset.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$here/.." && pwd)"
# shellcheck source=lab-env.sh
source "$here/lab-env.sh"

# untracked files count: the kit copies from disk. results/ may hold an uncommitted campaign.
[[ -z "$(git -C "$root" status --porcelain -- arms core dataset harness scripts spec)" ]] || { echo "owner-kit: commit first, the kit is stamped with HEAD" >&2; exit 1; }
tmp="$(mktemp -d "${TMPDIR:-/tmp}/lab-kit.XXXXXX")"
trap 'rm -rf "$tmp"' EXIT
kit="$tmp/kit"
[[ "${1:-}" != --dir ]] || kit="${2:?--dir needs a path}"
mkdir -p "$kit/root/spec" "$kit/root/dataset"

"$here/apple-slot" env BASALT_LAB_HOME="$tmp/home" "$here/labdrive-build.sh"
cp -R "$tmp/home/bin/labdrive.app" "$kit/"
cp "$root/harness/sampler/target/release/sampler" "$kit/"
cp "$root/harness/owner/lab-owner-run" "$root/harness/owner/Start owner run.command" "$kit/"
cp -R "$root/harness/owner/pages" "$kit/"
cp -R "$root/spec/scenarios" "$kit/root/spec/"
cp "$root/dataset/manifest.json" "$kit/root/dataset/"
# the arm files at their own paths, and the Rune pin env.json reads
(cd "$root" && for f in arms/*/arm*.toml arms/*/*/arm*.toml arms/rune/Cargo.toml; do
  [[ -f "$f" ]] || continue
  mkdir -p "$kit/root/$(dirname "$f")"
  cp "$f" "$kit/root/$f"
done)

core="$(git -C "$root" log -1 --format=%H -- core)"
printf '{"git_sha":"%s","core_sha":"%s"}\n' "$(git -C "$root" rev-parse HEAD)" "$core" >"$kit/root/stamp.json"
# every commit that holds this core: an arm's LabSha must be one of them
{ echo "$core"; git -C "$root" rev-list "$core..HEAD"; } >"$kit/core-shas"
[[ -z "${CAMPAIGN:-}" ]] || printf '%s\n' "$CAMPAIGN" >"$kit/campaign"

if [[ "${1:-}" == --dir ]]; then
  echo "owner-kit: assembled in $kit"
  exit 0
fi
zip="$tmp/tool-owner-kit-0.1.$(git -C "$root" rev-list --count HEAD).zip"
ditto -c -k "$kit" "$zip"
"$here/mac-deploy.sh" put "$zip"

# Last: the installer fetches the dataset after it took the zips, and takes no other until it is done.
"$here/target-seed.sh" clone core
"$here/apple-slot" cargo build --release --locked --manifest-path "$root/core/Cargo.toml" -p lab-cli --target-dir "$root/core/target"
mkdir -p "$tmp/lab/dataset"
cp "$root/core/target/release/lab" "$tmp/lab/lab-bin"
cp "$root/harness/owner/tool-lab" "$tmp/lab/lab"
cp "$root/dataset/manifest.json" "$tmp/lab/dataset/"
zip="$tmp/tool-lab-0.1.$(git -C "$root" rev-list --count HEAD).zip"
ditto -c -k "$tmp/lab" "$zip"
"$here/mac-deploy.sh" put "$zip"
