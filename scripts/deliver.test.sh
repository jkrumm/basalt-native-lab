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

# an arm directory below another (arms/tauri/cef) is found, runs make in its own directory and counts its parent's commits
for tid in tauri-cef tauri-wry; do
  expect_eq "$("$arms" field "$tid" id)" "$tid" "arm.toml of $tid"
  expect_eq "$("$arms" dir "$tid")" "${tid/tauri-/tauri/}" "dir of $tid"
  expect_eq "$("$arms" version tauri-cef)" "$("$arms" version "$tid")" "$tid shares the version of arms/tauri"
  expect_eq "$("$arms" key "$tid")" "${tid//-/_}" "key of $tid"
done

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
# The iPhone part: ids, the unreachable path (LAB_DEVICE=none) and a reachable phone from a fixture app list. No devicectl runs.
ios="$("$arms" ios)"
[[ -n "$ios" ]] || fail "no iPhone arm found in arms/*/arm*.toml"
iid="$(head -1 <<<"$ios")"
iver="$("$arms" version "$iid")"
ibundle="$("$arms" bundle "$iid")"
"$arms" select-ios "$iid" >/dev/null
if "$arms" select-ios "$id" >/dev/null 2>&1; then fail "select-ios accepted a Mac arm"; fi
if "$arms" select "$iid" >/dev/null 2>&1; then fail "select accepted an iPhone arm"; fi
expect_eq "$("$arms" pick macos "$iid" | wc -l | tr -d ' ')" 0 "pick macos of an iPhone id"
expect_eq "$("$arms" pick ios "$id" "$iid")" "$iid" "pick ios of a mixed list"
if "$arms" pick ios no-such-arm >/dev/null 2>&1; then fail "pick accepted an unknown arm"; fi

state="$tmp/state"
LAB_DEVICE=none XDG_STATE_HOME="$state" "$here/ios-deploy.sh" run "$iid" >/dev/null || fail "an unreachable phone failed the iPhone deploy"
line="$(tail -n 1 "$state/basalt-lab/deploy-ios.jsonl")"
expect_eq "$(jq -r '[.arm, .version, .result, .reason] | join("|")' <<<"$line")" "$iid|$iver|skipped|device unavailable" "unreachable line"
[[ -n "$(jq -r '.at // empty' <<<"$line")" ]] || fail "the deploy-ios line has no timestamp"
LAB_DEVICE=none XDG_STATE_HOME="$state" "$here/deploy.sh" "$iid" >/dev/null || fail "deploy of an iPhone arm with the phone away failed"
expect_eq "$(wc -l <"$state/basalt-lab/deploy-ios.jsonl" | tr -d ' ')" 2 "one line per arm and run"
if XDG_STATE_HOME="$state" "$here/deploy.sh" no-such-arm >/dev/null 2>&1; then fail "deploy accepted an unknown arm"; fi
out="$(LAB_DEVICE=none "$here/lab-verify.sh" "$iid")" || fail "verify failed with the phone away: $out"
expect_eq "$out" "iphone: unreachable (pending)" "verify with the phone away"

apps() { # <version>: the phone's app list holds the iPhone arm at that version
  printf '{"result":{"apps":[{"bundleIdentifier":"%s","version":"%s"},{"bundleIdentifier":"other.app","version":"9.9.9"}]}}\n' "$ibundle" "$1" >"$tmp/apps.json"
}
apps "$iver"
out="$(LAB_IOS_APPS_JSON="$tmp/apps.json" "$here/lab-verify.sh" "$iid")" || fail "current phone reported stale: $out"
[[ "$out" == *"version=$iver"* && "$out" == *ok ]] || fail "iPhone table lacks the version: $out"
LAB_IOS_APPS_JSON="$tmp/apps.json" XDG_STATE_HOME="$state" "$here/ios-deploy.sh" run "$iid" >/dev/null || fail "a current phone failed the iPhone deploy"
expect_eq "$(tail -n 1 "$state/basalt-lab/deploy-ios.jsonl" | jq -r '[.result, .reason] | join("|")')" "skipped|current" "current line"
apps 0.0.1
if LAB_IOS_APPS_JSON="$tmp/apps.json" "$here/lab-verify.sh" "$iid" >"$tmp/out" 2>&1; then fail "stale phone exited 0"; fi
grep -q STALE "$tmp/out" || fail "stale phone not marked"

echo "deliver.test: ok"
