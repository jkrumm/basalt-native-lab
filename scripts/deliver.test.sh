#!/usr/bin/env bash
# Hermetic checks of the delivery scripts: arm discovery, versions and names, and lab-verify against fixture installed.json
# files. Nothing here touches the MacBook, Apple or 1Password.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
arms="$here/arms.sh"
tmp="$(mktemp -d "${TMPDIR:-/tmp}/lab-deliver-test.XXXXXX")"
trap 'rm -rf "$tmp"' EXIT

fail() { echo "deliver.test: $*" >&2; exit 1; }
expect_eq() { [[ "$1" == "$2" ]] || fail "$3: got '$1', want '$2'"; }

mac="$("$arms" macos)"
[[ -n "$mac" ]] || fail "no Mac arm found in arms/*/arm.toml"
id="$(head -1 <<<"$mac")"
ver="$("$arms" version "$id")"
[[ "$ver" =~ ^0\.1\.[0-9]+$ ]] || fail "version of $id is $ver, want 0.1.N"
key="$("$arms" key "$id")"
[[ "$key" =~ ^[A-Za-z0-9_]+$ ]] || fail "key of $id is $key: the installer cuts a zip name at the first dash"
"$arms" select "$id" >/dev/null
if "$arms" select no-such-arm >/dev/null 2>&1; then fail "select accepted an unknown arm"; fi

fixture() { # <version> <quarantine>
  printf '{"apps":[{"arm":"%s","name":"X.app","bundle":"b","version":"%s","build":"1","labsha":"abc1234","installed_at":"2026-12-21T10:00:00Z","quarantine":"%s"}]}\n' "$key" "$1" "$2" >"$tmp/installed.json"
}

fixture "$ver" absent
out="$(LAB_INSTALLED_JSON="$tmp/installed.json" "$here/lab-verify.sh" "$id")" || fail "current install reported stale: $out"
[[ "$out" == *"version=$ver"* && "$out" == *"quarantine=false"* && "$out" == *abc1234* ]] || fail "report lacks version, quarantine or LabSha: $out"

fixture "$ver" present
out="$(LAB_INSTALLED_JSON="$tmp/installed.json" "$here/lab-verify.sh" "$id")" || fail "quarantine report failed"
[[ "$out" == *"quarantine=true"* ]] || fail "quarantine present not reported: $out"

fixture 0.0.1 absent
if LAB_INSTALLED_JSON="$tmp/installed.json" "$here/lab-verify.sh" "$id" >"$tmp/out" 2>&1; then fail "stale install exited 0"; fi
grep -q STALE "$tmp/out" || fail "stale install not marked"

echo '{"apps":[]}' >"$tmp/installed.json"
if LAB_INSTALLED_JSON="$tmp/installed.json" "$here/lab-verify.sh" "$id" >"$tmp/out" 2>&1; then fail "missing install exited 0"; fi
grep -q "not installed" "$tmp/out" || fail "missing install not marked"

fixture "$ver" absent
expect_eq "$(LAB_INSTALLED_JSON="$tmp/installed.json" "$here/lab-verify.sh" version)" abc1234 "make version"
echo "deliver.test: ok"
