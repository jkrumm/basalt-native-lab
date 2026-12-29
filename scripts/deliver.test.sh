#!/usr/bin/env bash
# Hermetic checks of the delivery scripts: arm discovery, versions and names, and lab-verify against fixture installed.json
# files. Nothing here touches the MacBook, Apple or 1Password.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
arms="$here/arms.sh"
tmp="$(mktemp -d "${TMPDIR:-/tmp}/lab-deliver-test.XXXXXX")"
trap 'rm -rf "$tmp"' EXIT

export XDG_STATE_HOME="$tmp/xdg" # verify and deploy read the outbox there, never the host's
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
# A deploy that builds or pushes this arm: its arm at that version is pending, not stale. The mark is named by the pid of its run,
# and only a live mac-deploy.sh process counts: a run that is gone, a pid another process took, or a deploy of another version
# excuses nothing.
bash -c 'exec -a mac-deploy.sh sleep 300' &
live=$!
sleep 300 &
reused=$!
echo '{"apps":[]}' >"$tmp/installed.json"
mkdir -p "$tmp/xdg/basalt-lab/deploying"
printf '%s %s\n' "$key" "$ver" >"$tmp/xdg/basalt-lab/deploying/$live"
out="$(LAB_INSTALLED_JSON="$tmp/installed.json" "$here/lab-verify.sh" "$id")" || fail "a running deploy of $id is not pending: $out"
[[ "$out" == *PENDING* ]] || fail "a running deploy is not marked pending: $out"
rm "$tmp/xdg/basalt-lab/deploying/$live"
printf '%s %s\n' "$key" "$ver" >"$tmp/xdg/basalt-lab/deploying/$reused"
if LAB_INSTALLED_JSON="$tmp/installed.json" "$here/lab-verify.sh" "$id" >"$tmp/out" 2>&1; then fail "a pid another process took excused a stale arm"; fi
grep -q STALE "$tmp/out" || fail "a reused pid is not marked stale: $(cat "$tmp/out")"
rm "$tmp/xdg/basalt-lab/deploying/$reused"
sh -c 'exit 0' &
dead=$!
wait "$dead"
printf '%s %s\n' "$key" "$ver" >"$tmp/xdg/basalt-lab/deploying/$dead"
if LAB_INSTALLED_JSON="$tmp/installed.json" "$here/lab-verify.sh" "$id" >"$tmp/out" 2>&1; then fail "a deploy that died excused a stale arm"; fi
grep -q STALE "$tmp/out" || fail "a deploy that died is not marked stale: $(cat "$tmp/out")"
rm "$tmp/xdg/basalt-lab/deploying/$dead"
printf '%s 0.0.0\n' "$key" >"$tmp/xdg/basalt-lab/deploying/$live"
if LAB_INSTALLED_JSON="$tmp/installed.json" "$here/lab-verify.sh" "$id" >"$tmp/out" 2>&1; then fail "a deploy of another version excused a stale arm"; fi
rm -rf "$tmp/xdg/basalt-lab/deploying"
kill "$live" "$reused" 2>/dev/null || true

# The iPhone part: ids, the unreachable path (LAB_DEVICE=none) and a reachable phone from a fixture app list. No devicectl runs.
ios="$("$arms" ios)"
[[ -n "$ios" ]] || fail "no iPhone arm found in arms/*/arm*.toml"
iid="$(for i in $ios; do [[ -n "$("$arms" field "$i" hold)" ]] || { echo "$i"; break; }; done)"
[[ -n "$iid" ]] || fail "every iPhone arm is held"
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
# Current needs the installed line that names the LabSha of that version (the phone lane compares it)
printf '{"arm":"%s","version":"%s","result":"installed","labsha":"abc1234"}\n' "$iid" "$iver" >>"$state/basalt-lab/deploy-ios.jsonl"
LAB_IOS_APPS_JSON="$tmp/apps.json" XDG_STATE_HOME="$state" "$here/ios-deploy.sh" run "$iid" >/dev/null || fail "a current phone failed the iPhone deploy"
expect_eq "$(tail -n 1 "$state/basalt-lab/deploy-ios.jsonl" | jq -r '[.result, .reason] | join("|")')" "skipped|current" "current line"
apps 0.0.1
if LAB_IOS_APPS_JSON="$tmp/apps.json" "$here/lab-verify.sh" "$iid" >"$tmp/out" 2>&1; then fail "stale phone exited 0"; fi
grep -q STALE "$tmp/out" || fail "stale phone not marked"

# An away MacBook, against a throwaway repo with one Mac arm: real scripts, a fake macbook-file (which also plays the
# installer), and stubs for the build and the signing.
lab="$tmp/lab"
mkdir -p "$lab/scripts" "$lab/arms/demo/out/Demo.app/Contents" "$tmp/bin" "$tmp/mac/inbox/rejected"
cp "$here"/{arms,deploy,mac-deploy,lab-verify,lab-env,lab-outbox,verify-signature,apple-credentials,ios-deploy,lab-device}.sh "$lab/scripts/"
mv "$lab/scripts/verify-signature.sh" "$lab/scripts/verify-signature.real.sh"
printf '#!/bin/sh\nexit 0\n' >"$lab/scripts/verify-signature.sh"
printf '#!/bin/sh\nexit 0\n' >"$lab/scripts/mac-sign.sh"
printf '#!/bin/sh\nexit 0\n' >"$lab/scripts/apple-slot"
chmod +x "$lab/scripts/"*
printf 'id = "demo"\nplatform = "macos"\napp_path = "arms/demo/out/Demo.app"\nbundle_id = "x.demo"\n' >"$lab/arms/demo/arm.toml"
app="$lab/arms/demo/out/Demo.app"
/usr/libexec/PlistBuddy -c "Add :CFBundleIdentifier string x.demo" "$app/Contents/Info.plist" >/dev/null
cat >"$tmp/bin/macbook-file" <<'FAKE'
#!/usr/bin/env bash
mac="$FAKE_MAC"
[[ ! -e "$mac/away" ]] || exit 69
if [[ -e "$mac/denied" ]]; then # what the real one prints and returns when ssh fails on auth
  echo "user@macbook: Permission denied (publickey)." >&2
  echo "macbook-file: the MacBook is unreachable (asleep or off the tailnet): try again later" >&2
  exit 69
fi
case "$1" in
  ls)
    case "${2:-}" in
      */rejected) ls "$mac/inbox/rejected" ;;
      *) ls "$mac/inbox" ;;
    esac
    ;;
  get)
    f="$mac/installed.json"
    [[ "$2" != *.why ]] || f="$mac/inbox/rejected/${2##*/}"
    [[ -f "$f" ]] || { echo notfound >&2; exit 1; }
    cp "$f" "$3/${2##*/}"
    ;;
  put)
    cp "$2" "$mac/inbox/"
    [[ "$2" == *.sha256 ]] || exit 0
    zip="${2##*/}"; zip="${zip%.sha256}"
    (cd "$mac/inbox" && shasum -a 256 -c "$zip.sha256" >/dev/null) || exit 1
    [[ ! -e "$mac/hold" ]] || exit 0 # the installer is busy: the zip stays in the inbox
    if [[ -e "$mac/reject" ]]; then
      echo "another Team ID" >"$mac/inbox/rejected/$zip.why"
    else
      name="${zip#app-}"; ver="${name##*-}"
      printf '{"apps":[{"arm":"%s","version":"%s","labsha":"%s","installed_at":"2026-01-01T00:00:00Z","quarantine":"absent"}]}\n' \
        "${name%-*}" "${ver%.zip}" "$(cat "$mac/sha")" >"$mac/installed.json"
      echo "$zip" >>"$mac/log"
    fi
    rm -f "$mac/inbox/$zip" "$mac/inbox/$zip.sha256"
    ;;
esac
FAKE
chmod +x "$tmp/bin/macbook-file"
git -C "$lab" init -q
commit() { # a change below arms/demo: the next version
  echo "$1" >>"$lab/arms/demo/change"
  git -C "$lab" add arms/demo/arm.toml arms/demo/change
  git -C "$lab" -c user.name=t -c user.email=t@example.com -c commit.gpgsign=false commit -qm "$1"
  git -C "$lab" rev-parse --short HEAD >"$tmp/mac/sha"
}
in_lab() { # <script> [args]
  local script="$1"
  shift
  PATH="$tmp/bin:$PATH" FAKE_MAC="$tmp/mac" XDG_STATE_HOME="$tmp/labstate" LAB_ENV_FILE=/dev/null MACBOOK_SSH="" "$lab/scripts/$script" "$@"
}
held() { (cd "$tmp/labstate/basalt-lab/outbox" && ls -- *.zip 2>/dev/null || true); }

commit one
: >"$tmp/mac/away"
out="$(in_lab mac-deploy.sh run)" || fail "deploy with the MacBook away failed: $out"
[[ "$out" == *"macbook: unreachable (pending): demo 0.1.1"* ]] || fail "deploy does not say pending: $out"
out="$(in_lab lab-verify.sh demo)" || fail "verify with the MacBook away failed: $out"
[[ "$out" == *"macbook: unreachable (pending)"* && "$out" == *"0.1.1 waits in the outbox"* ]] || fail "verify does not say pending: $out"
expect_eq "$(in_lab lab-verify.sh version)" "$(cat "$tmp/mac/sha")" "version of a pending build"

commit two
in_lab mac-deploy.sh run >/dev/null || fail "a second deploy with the MacBook away failed"
expect_eq "$(held)" app-demo-0.1.2.zip "only the newest version waits"
in_lab mac-deploy.sh flush >/dev/null || fail "the job failed with the MacBook away"

# a refused ssh login is not an away MacBook: deploy, flush and verify fail, and the build stays in the outbox
rm "$tmp/mac/away"
: >"$tmp/mac/denied"
for cmd in "mac-deploy.sh run" "mac-deploy.sh flush" "lab-verify.sh demo"; do
  # shellcheck disable=SC2086 # the script and its verb
  if in_lab $cmd >"$tmp/out" 2>&1; then fail "$cmd with ssh refused exited 0: $(cat "$tmp/out")"; fi
  grep -q "Permission denied" "$tmp/out" || fail "$cmd does not name the refusal: $(cat "$tmp/out")"
  if grep -q "unreachable (pending)" "$tmp/out"; then fail "$cmd reads a refused login as pending: $(cat "$tmp/out")"; fi
done
expect_eq "$(held)" app-demo-0.1.2.zip "a refused login keeps the outbox"
rm "$tmp/mac/denied"

in_lab mac-deploy.sh flush >/dev/null || fail "the job failed with the MacBook back"
expect_eq "$(held)" "" "the outbox after the job"
expect_eq "$(cat "$tmp/mac/log")" app-demo-0.1.2.zip "what reached the MacBook"
out="$(in_lab lab-verify.sh demo)" || fail "verify after the job failed: $out"
[[ "$out" == *"version=0.1.2"* && "$out" == *ok ]] || fail "verify after the job is not ok: $out"

: >"$tmp/mac/away"
out="$(in_lab lab-verify.sh demo)" || fail "verify of a delivered arm with the MacBook away failed: $out"
[[ "$out" == *"ok (last seen)"* ]] || fail "a delivered arm is not judged as last seen: $out"
commit three
if in_lab lab-verify.sh demo >"$tmp/out" 2>&1; then fail "an arm in neither place exited 0"; fi
grep -q STALE "$tmp/out" || fail "an arm in neither place is not marked"

# A held iPhone arm is neither built nor stale: the phone holds nothing, deploy and verify both pass and give the reason.
mkdir -p "$lab/arms/phone"
printf 'id = "phone-ios"\nplatform = "ios"\nbundle_id = "x.phone"\nhold = "a portal step"\n' >"$lab/arms/phone/arm-ios.toml"
printf '{"result":{"apps":[]}}\n' >"$tmp/noapps.json"
out="$(LAB_IOS_APPS_JSON="$tmp/noapps.json" in_lab ios-deploy.sh run)" || fail "a held arm failed the deploy: $out"
[[ "$out" == *"skipped, held: a portal step" ]] || fail "deploy does not name the hold: $out"
out="$(LAB_IOS_APPS_JSON="$tmp/noapps.json" in_lab ios-deploy.sh table)" || fail "a held arm is stale: $out"
[[ "$out" == *"held: a portal step (pending)"* ]] || fail "the table does not name the hold: $out"
rm -rf "$lab/arms/phone"

# The iPhone recipe runs outside the Apple slot, so a compile in it holds no Apple slot; devicectl runs inside it.
mkdir -p "$lab/arms/phone"
printf 'id = "phone-ios"\nplatform = "ios"\nbundle_id = "x.phone"\napp_path = "arms/phone/Phone.app"\n' >"$lab/arms/phone/arm-ios.toml"
cat >"$lab/arms/phone/Makefile" <<'RECIPE'
device:
	@echo "$${LAB_APPLE_SLOT:-none}" >held
	@mkdir -p Phone.app
	@/usr/libexec/PlistBuddy -c "Add :CFBundleIdentifier string x.phone" -c "Add :CFBundleShortVersionString string $$LAB_VERSION" -c "Add :LabSha string $$LAB_SHA" Phone.app/Info.plist >/dev/null
RECIPE
printf '#!/bin/sh\necho "$2" >>"%s"\nLAB_APPLE_SLOT=1 exec "$@"\n' "$tmp/slotted" >"$lab/scripts/apple-slot"
cat >"$tmp/bin/xcrun" <<'FAKE'
#!/usr/bin/env bash
[[ "${LAB_APPLE_SLOT:-}" == 1 ]] || { echo "xcrun outside the Apple slot: $*" >&2; exit 1; }
if [[ "$2 $3" == "device install" ]]; then : >"$FAKE_MAC/phone-installed"; exit 0; fi
apps='[]'
if [[ -e "$FAKE_MAC/phone-installed" ]]; then apps="[{\"bundleIdentifier\":\"x.phone\",\"version\":\"$FAKE_VER\"}]"; fi
printf '{"result":{"apps":%s}}\n' "$apps" >"${@: -1}"
FAKE
chmod +x "$tmp/bin/xcrun"
fake_ver="$("$lab/scripts/arms.sh" version phone-ios)"
out="$(env -u LAB_APPLE_SLOT FAKE_VER="$fake_ver" LAB_DEVICE=phone PATH="$tmp/bin:$PATH" FAKE_MAC="$tmp/mac" XDG_STATE_HOME="$tmp/labstate" LAB_ENV_FILE=/dev/null "$lab/scripts/ios-deploy.sh" run phone-ios 2>&1)" \
  || fail "the iPhone deploy failed: $out"
[[ "$out" == *"$fake_ver installed"* ]] || fail "the iPhone arm was not installed: $out"
expect_eq "$(cat "$lab/arms/phone/held")" none "the device recipe ran inside the Apple slot"
expect_eq "$(tr '\n' ' ' <"$tmp/slotted")" "_reach _install " "what took the Apple slot"
printf '#!/bin/sh\nexit 2\n' >"$lab/scripts/apple-slot"
if LAB_DEVICE=phone XDG_STATE_HOME="$tmp/labstate" LAB_ENV_FILE=/dev/null "$lab/scripts/ios-deploy.sh" run phone-ios >"$tmp/out" 2>&1; then
  fail "a broken Apple slot read as an unreachable phone: $(cat "$tmp/out")"
fi
rm -rf "$lab/arms/phone" "$tmp/bin/xcrun"
printf '#!/bin/sh\nexit 0\n' >"$lab/scripts/apple-slot"

# a wrong signature fails, away or not, and reaches no outbox; so does the installer's rejection
cp "$lab/scripts/verify-signature.real.sh" "$lab/scripts/verify-signature.sh"
if in_lab mac-deploy.sh run >"$tmp/out" 2>&1; then fail "an unsigned app deployed"; fi
grep -q "not Developer ID signed" "$tmp/out" || fail "the signature is not named: $(cat "$tmp/out")"
expect_eq "$(held)" "" "the outbox after a wrong signature"
printf '#!/bin/sh\nexit 0\n' >"$lab/scripts/verify-signature.sh"
rm "$tmp/mac/away"
# an installer that does not take the zip in time fails a deploy, not the job, and the zip stays
: >"$tmp/mac/hold"
if DEPLOY_WAIT_S=1 in_lab mac-deploy.sh run >"$tmp/out" 2>&1; then fail "a zip left in the inbox did not fail the deploy"; fi
grep -q "still in the MacBook inbox" "$tmp/out" || fail "the held zip is not named: $(cat "$tmp/out")"
DEPLOY_WAIT_S=1 in_lab mac-deploy.sh flush >/dev/null || fail "the job failed on a held zip"
expect_eq "$(held)" app-demo-0.1.3.zip "a held zip stays in the outbox"
rm "$tmp/mac/hold" "$tmp/mac/inbox/"app-*
commit four
: >"$tmp/mac/reject"
if in_lab mac-deploy.sh run >"$tmp/out" 2>&1; then fail "a rejected zip exited 0"; fi
grep -q "another Team ID" "$tmp/out" || fail "the rejection's reason is missing: $(cat "$tmp/out")"
expect_eq "$(held)" "" "the outbox after a rejection"

# The MacBook's dataset manifest: a fake ssh runs the command with the fake MacBook as its home
cat >"$tmp/bin/ssh" <<'FAKE'
#!/usr/bin/env bash
[[ ! -e "$FAKE_MAC/away" ]] || exit 255
cmd="${!#}"
[[ "$cmd" != dotfiles-sync ]] || exit 0
HOME="$FAKE_MAC/home" sh -c "$cmd"
FAKE
chmod +x "$tmp/bin/ssh"
rm "$tmp/mac/reject"
in_mac() { PATH="$tmp/bin:$PATH" FAKE_MAC="$tmp/mac" XDG_STATE_HOME="$tmp/labstate" LAB_ENV_FILE=/dev/null MACBOOK_SSH=fake "$lab/scripts/$1" "${@:2}"; }
mkdir -p "$lab/dataset" "$tmp/mac/home/BasaltLab"
echo new >"$lab/dataset/manifest.json"
want="$(shasum -a 256 "$lab/dataset/manifest.json" | cut -d' ' -f1)"
copy="$tmp/mac/home/BasaltLab/dataset/manifest.json"
in_mac mac-deploy.sh flush >/dev/null || fail "flush without a dataset on the MacBook failed"
[[ ! -e "${copy%/*}" ]] || fail "a MacBook without a dataset got a manifest"
mkdir "${copy%/*}"
echo old >"$copy"
out="$(in_mac lab-verify.sh demo 2>&1)" || true
[[ "$out" == *"differs from this checkout's $want"* ]] || fail "verify does not report a differing manifest: $out"
: >"$tmp/mac/home/BasaltLab/run.lock"
in_mac mac-deploy.sh flush >/dev/null || fail "flush during a run failed"
expect_eq "$(cat "$copy")" old "the manifest during a run"
rm "$tmp/mac/home/BasaltLab/run.lock"
in_mac mac-deploy.sh flush >/dev/null || fail "flush with a differing manifest failed"
expect_eq "$(cat "$copy")" new "the MacBook's manifest after a flush"
out="$(in_mac lab-verify.sh demo 2>&1)" || true
[[ "$out" == *"dataset manifest sha256=$want  ok"* ]] || fail "verify does not report the manifest sha: $out"

# An iPhone-only change: a whole deploy rebuilds no Mac arm, and make version still names a LabSha that holds it
rm "$tmp/mac/inbox/rejected/"*.why # commit four's rejection
in_lab mac-deploy.sh run >/dev/null || fail "deploy before the iPhone-only case failed"
macsha="$(in_lab lab-verify.sh version)"
mkdir -p "$lab/arms/phone"
printf 'id = "phone-ios"\nplatform = "ios"\nbundle_id = "x.phone"\n' >"$lab/arms/phone/arm-ios.toml"
git -C "$lab" add arms/phone
git -C "$lab" -c user.name=t -c user.email=t@example.com -c commit.gpgsign=false commit -qm phone
head="$(git -C "$lab" rev-parse --short HEAD)"
expect_eq "$(in_lab lab-verify.sh version)" "$macsha" "version before the deploy"
LAB_DEVICE=none in_lab deploy.sh demo >/dev/null || fail "a deploy of one arm failed"
expect_eq "$(in_lab lab-verify.sh version)" "$macsha" "version after a deploy of one arm"
LAB_DEVICE=none in_lab deploy.sh >/dev/null || fail "deploy of an iPhone-only change failed"
expect_eq "$(in_lab lab-verify.sh version)" "$head" "version after the deploy of an iPhone-only change"
# The factory names its commits: a commit counts after ARMS once every arm it changes was deployed, others' changes aside
mkdir -p "$lab/arms/pad"
printf 'id = "pad-ios"\nplatform = "ios"\nbundle_id = "x.pad"\n' >"$lab/arms/pad/arm-ios.toml"
echo other >>"$lab/arms/demo/change"
git -C "$lab" add arms/demo/change arms/pad
git -C "$lab" -c user.name=t -c user.email=t@example.com -c commit.gpgsign=false commit -qm "another lead's Mac change, never deployed"
echo both >>"$lab/arms/phone/change"
echo both >>"$lab/arms/pad/change"
git -C "$lab" add arms/phone arms/pad
git -C "$lab" -c user.name=t -c user.email=t@example.com -c commit.gpgsign=false commit -qm both
both="$(git -C "$lab" rev-parse HEAD)"
asked() { git -C "$lab" rev-parse "$(FACTORY_COMMITS="$both" in_lab lab-verify.sh version)"; }
LAB_DEVICE=none in_lab deploy.sh phone-ios >/dev/null || fail "a deploy of one iPhone arm failed"
[[ "$(asked)" != "$both" ]] || fail "a commit counts as deployed with one of its arms not deployed"
LAB_DEVICE=none in_lab deploy.sh pad-ios >/dev/null || fail "a deploy of the other iPhone arm failed"
expect_eq "$(asked)" "$both" "version of a commit whose arms were all deployed by ARMS"
expect_eq "$(in_lab lab-verify.sh version)" "$head" "a plain version after deploys by ARMS"
commit five
expect_eq "$(in_lab lab-verify.sh version)" "$head" "version does not move to an undeployed Mac change"
git -C "$lab" rev-parse --short HEAD >"$tmp/labstate/basalt-lab/deployed"
expect_eq "$(in_lab lab-verify.sh version)" "$macsha" "a recorded HEAD with a Mac change since the LabSha"

# HEAD moves while a Mac arm builds: the version the arm was built at is the one staged and pushed, and the deploy exits 0
commit six
pinned_mac_sha="$(git -C "$lab" rev-parse --short HEAD)"
pinned_mac_ver="$("$lab/scripts/arms.sh" version demo)"
cat >"$tmp/move-mac.sh" <<MOVE
echo moved >>"$lab/arms/demo/change"
git -C "$lab" add arms/demo/change
git -C "$lab" -c user.name=t -c user.email=t@example.com -c commit.gpgsign=false commit -qm seven
MOVE
cat >"$lab/scripts/apple-slot" <<'STUB'
#!/bin/sh
if [ "$1" = --build ] && [ -e "$FAKE_MAC/moves" ]; then rm -f "$FAKE_MAC/moves"; sh "$FAKE_MOVE"; fi
exit 0
STUB
: >"$tmp/mac/moves"
export FAKE_MOVE="$tmp/move-mac.sh"
out="$(in_lab mac-deploy.sh run 2>&1)" || fail "a Mac arm whose HEAD moved while it built failed: $out"
[[ "$(git -C "$lab" rev-parse --short HEAD)" != "$pinned_mac_sha" ]] || fail "the Mac test did not move HEAD"
expect_eq "$(tail -n 1 "$tmp/mac/log")" "app-demo-$pinned_mac_ver.zip" "the version that reached the MacBook"
expect_eq "$(held)" "" "the outbox after a deploy whose HEAD moved"

# the same for an iPhone arm: a commit lands while its device recipe runs, and the install is recorded at the version it built
rm -rf "$lab/arms/phone/Phone.app" "$tmp/mac/phone-installed"
mkdir -p "$lab/arms/phone"
printf 'id = "phone-ios"\nplatform = "ios"\nbundle_id = "x.phone"\napp_path = "arms/phone/Phone.app"\n' >"$lab/arms/phone/arm-ios.toml"
printf 'device:\n\t@if [ -n "$$MOVE_HEAD" ]; then sh "$$MOVE_HEAD"; fi\n\t@mkdir -p Phone.app\n\t@/usr/libexec/PlistBuddy -c "Add :CFBundleIdentifier string x.phone" -c "Add :CFBundleShortVersionString string $$LAB_VERSION" -c "Add :LabSha string $$LAB_SHA" Phone.app/Info.plist >/dev/null\n' >"$lab/arms/phone/Makefile"
cat >"$tmp/move-ios.sh" <<MOVE
echo moved >>"$lab/arms/phone/change"
git -C "$lab" add arms/phone/change
git -C "$lab" -c user.name=t -c user.email=t@example.com -c commit.gpgsign=false commit -qm eight
MOVE
cat >"$lab/scripts/apple-slot" <<'STUB'
#!/bin/sh
LAB_APPLE_SLOT=1 exec "$@"
STUB
cat >"$tmp/bin/xcrun" <<'FAKE'
#!/bin/sh
[ "$LAB_APPLE_SLOT" = 1 ] || { echo "xcrun outside the Apple slot: $*" >&2; exit 1; }
if [ "$2 $3" = "device install" ]; then : >"$FAKE_MAC/phone-installed"; exit 0; fi
apps='[]'
if [ -e "$FAKE_MAC/phone-installed" ]; then apps='[{"bundleIdentifier":"x.phone","version":"'"$FAKE_VER"'"}]'; fi
for last; do :; done
printf '{"result":{"apps":%s}}\n' "$apps" >"$last"
FAKE
chmod +x "$tmp/bin/xcrun"
ios_ver="$("$lab/scripts/arms.sh" version phone-ios)"
ios_sha="$(git -C "$lab" rev-parse --short HEAD)"
out="$(env -u LAB_APPLE_SLOT FAKE_VER="$ios_ver" MOVE_HEAD="$tmp/move-ios.sh" LAB_DEVICE=phone PATH="$tmp/bin:$PATH" FAKE_MAC="$tmp/mac" XDG_STATE_HOME="$tmp/labstate" LAB_ENV_FILE=/dev/null "$lab/scripts/ios-deploy.sh" run phone-ios 2>&1)" \
  || fail "an iPhone arm whose HEAD moved while it built failed: $out"
[[ "$(git -C "$lab" rev-parse --short HEAD)" != "$ios_sha" ]] || fail "the iPhone test did not move HEAD"
expect_eq "$(tail -n 1 "$tmp/labstate/basalt-lab/deploy-ios.jsonl" | jq -r '[.arm, .version, .result, .labsha] | join("|")')" "phone-ios|$ios_ver|installed|$ios_sha" "the iPhone line after HEAD moved"

# A deploy that is still building: verify is pending, not stale. The fake apple-slot holds the build until the test releases it,
# and a deploy whose build fails leaves no mark behind, so verify is stale again.
rm -f "$tmp/mac/away" "$tmp/mac/denied" "$tmp/mac/hold" "$tmp/mac/reject" "$tmp/mac/building" "$tmp/mac/release" "$tmp/mac/fail-build"
rm -f "$tmp/mac/inbox/"app-*
cat >"$lab/scripts/apple-slot" <<'STUB'
#!/bin/sh
# --build holds the slot until the test releases it (bounded, so an aborted test leaves no loop behind), then fails when asked
if [ "$1" = --build ]; then
  : >"$FAKE_MAC/building"
  i=0
  while [ ! -e "$FAKE_MAC/release" ] && [ "$i" -lt 300 ]; do sleep 0.1; i=$((i + 1)); done
  [ ! -e "$FAKE_MAC/fail-build" ] || exit 1
fi
exit 0
STUB
commit five
want="$("$lab/scripts/arms.sh" version demo)"
in_lab mac-deploy.sh run >"$tmp/run1.out" 2>&1 &
run1=$!
for _ in $(seq 100); do [[ -e "$tmp/mac/building" ]] && break; sleep 0.1; done
[[ -e "$tmp/mac/building" ]] || fail "the build never started: $(cat "$tmp/run1.out")"
out="$(in_lab lab-verify.sh demo)" || fail "verify during a running deploy failed: $out"
[[ "$out" == *"is being deployed  PENDING"* ]] || fail "verify during a running deploy is not pending: $out"
: >"$tmp/mac/fail-build"
: >"$tmp/mac/release"
if wait "$run1"; then fail "a deploy whose build failed exited 0: $(cat "$tmp/run1.out")"; fi
expect_eq "$(ls "$tmp/labstate/basalt-lab/deploying" | wc -l | tr -d ' ')" 0 "the mark of a failed deploy"
if in_lab lab-verify.sh demo >"$tmp/out" 2>&1; then fail "a failed deploy left verify green: $(cat "$tmp/out")"; fi
grep -q STALE "$tmp/out" || fail "a failed deploy is not marked stale: $(cat "$tmp/out")"
rm "$tmp/mac/fail-build"
in_lab mac-deploy.sh run >/dev/null 2>&1 || fail "the rerun of the deploy failed"
out="$(in_lab lab-verify.sh demo)" || fail "verify after the rerun failed: $out"
[[ "$out" == *"version=$want"* && "$out" == *ok ]] || fail "verify after the rerun is not ok: $out"

# The hold: deploy and flush keep the app in the outbox and say why, a tool zip still goes, and release pushes what waited.
# No Mac app may be in the MacBook's inbox or log while it is set.
in_lab mac-deploy.sh hold "campaign-1 is compared" >/dev/null || fail "hold failed"
commit held
want="$("$lab/scripts/arms.sh" version demo)"
: >"$tmp/mac/log"
out="$(in_lab mac-deploy.sh run 2>&1)" || fail "a held deploy failed: $out"
[[ "$out" == *"held, no Mac app is pushed: campaign-1 is compared"*"pending: demo $want"* ]] || fail "a held deploy does not say why: $out"
out="$(in_lab mac-deploy.sh flush 2>&1)" || fail "a held flush failed: $out"
[[ "$out" == *"campaign-1 is compared"* ]] || fail "a held flush does not say why: $out"
expect_eq "$(cat "$tmp/mac/log")" "" "what reached the MacBook under the hold"
out="$(in_lab lab-verify.sh demo)" || fail "verify under the hold is not pending: $out"
[[ "$out" == *"waits in the outbox  PENDING"* ]] || fail "verify under the hold: $out"
: >"$tmp/tool-kit-1.zip"
in_lab mac-deploy.sh put "$tmp/tool-kit-1.zip" >/dev/null 2>&1 || fail "a tool zip did not go under the hold"
expect_eq "$(cat "$tmp/mac/log")" "tool-kit-1.zip" "what reached the MacBook under the hold"
in_lab mac-deploy.sh release-hold >/dev/null || fail "release failed"
out="$(in_lab mac-deploy.sh flush 2>&1)" || fail "the flush after the release failed: $out"
expect_eq "$(tail -n 1 "$tmp/mac/log")" "app-demo-$want.zip" "the app after the release"

echo "deliver.test: ok"
