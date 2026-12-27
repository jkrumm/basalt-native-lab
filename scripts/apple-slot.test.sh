#!/usr/bin/env bash
# Hermetic check of apple-slot: a stub `factory` with the apple class, stub commands; no Apple tool, no real slot.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
tmp="$(mktemp -d "${TMPDIR:-/tmp}/apple-slot-test.XXXXXX")"
trap 'touch "$tmp/release"; wait; rm -rf "$tmp"' EXIT
fail() { echo "apple-slot.test: $*" >&2; exit 1; }

mkdir -p "$tmp/bin"
# `factory slot run --name <n> -- <cmd…>` as far as the wrapper depends on it: inside a held slot the command runs bare,
# a name ending -apple has one holder at a time, and a wait that runs out is exit 75.
cat >"$tmp/bin/factory" <<SH
#!/usr/bin/env bash
again=""; if [[ \$3 == --again ]]; then again=1; set -- "\$1" "\$2" "\${@:4}"; fi
name=\$4; shift 5
[[ -z "\$again" ]] || echo "\$name" >>"$tmp/again"
[[ "\${FACTORY_SLOT_ACTIVE:-}" != 1 ]] || exec "\$@"
echo "\$name" >>"$tmp/names"
export FACTORY_SLOT_ACTIVE=1
[[ "\$name" == *-apple ]] || exec "\$@"
limit=\$(( SECONDS + \${FACTORY_SLOT_WAIT_MS:-60000} / 1000 ))
until mkdir "$tmp/class" 2>/dev/null; do
  holder="\$(cat "$tmp/class/pid" 2>/dev/null)"
  if [[ -n "\$holder" ]] && ! kill -0 "\$holder" 2>/dev/null; then rm -rf "$tmp/class"; continue; fi
  (( SECONDS < limit )) || exit 75
  sleep 0.1
done
echo \$\$ >"$tmp/class/pid"
"\$@"
rc=\$?
rm -rf "$tmp/class"
exit \$rc
SH
chmod +x "$tmp/bin/factory"
cp "$tmp/bin/factory" "$tmp/factory"
unset LAB_APPLE_SLOT FACTORY_SLOT_ACTIVE FACTORY_SLOT_OPEN FACTORY_SLOT_WAIT_MS
export HOME="$tmp" LAB_ENV_FILE="$tmp/env" XDG_STATE_HOME="$tmp/state" PATH="$tmp/bin:$PATH"

until_true() { # <command…>: within ten seconds
  local _
  for _ in $(seq 1 100); do if "$@"; then return 0; fi; sleep 0.1; done
  fail "timed out waiting for: $*"
}
hold() { # another repo's Apple job, until $tmp/release
  rm -f "$tmp/release" "$tmp/held"
  factory slot run --name other-apple -- sh -c 'touch "$1/held"; while [ ! -e "$1/release" ]; do sleep 0.1; done' hold "$tmp" &
  until_true test -e "$tmp/held"
}

# An Apple step asks for the apple class under this repo's name, and its exit code is the run's.
rc=0; "$here/apple-slot" sh -c 'exit 7' || rc=$?
[[ $rc == 7 ]] || fail "exit code $rc, want 7"
[[ "$(cat "$tmp/names")" == basalt-native-lab-apple ]] || fail "slot names: $(cat "$tmp/names")"

# A step inside a step runs bare: it does not wait for its own class.
FACTORY_SLOT_WAIT_MS=1000 "$here/apple-slot" "$here/apple-slot" true || fail "a nested step waited for itself"

# While another repo holds the class a step waits and gives up with 75. A build runs beside it, and an Apple step inside
# that build's slot still waits.
hold
rc=0; FACTORY_SLOT_WAIT_MS=1000 "$here/apple-slot" touch "$tmp/ran" || rc=$?
[[ $rc == 75 && ! -e "$tmp/ran" ]] || fail "a step beside a held class: exit $rc"
rc=0; "$here/apple-slot" --build sh -c 'touch "$1/built"; exit 9' b "$tmp" || rc=$?
[[ $rc == 9 && -e "$tmp/built" ]] || fail "a build beside a held class: exit $rc"
rc=0; FACTORY_SLOT_WAIT_MS=1000 "$here/apple-slot" --build "$here/apple-slot" touch "$tmp/nested" || rc=$?
[[ $rc == 75 && ! -e "$tmp/nested" ]] || fail "an Apple step inside a build went past the held class: exit $rc"
# A build and an Apple step both run again on a green tree: a later step reads what they leave behind.
for name in basalt-native-lab-apple basalt-native-lab-build; do
  grep -qx "$name" "$tmp/again" || fail "no --again for $name"
done
touch "$tmp/release"; wait

# The simulator stays up between --sim steps. xcrun is a fake that records each call; sysctl gives the pressure level.
printf '#!/bin/sh\necho "$*" >>"%s/xcrun"\n' "$tmp" >"$tmp/bin/xcrun"
printf '#!/bin/sh\ncat "%s/pressure"\n' "$tmp" >"$tmp/bin/sysctl"
chmod +x "$tmp/bin/xcrun" "$tmp/bin/sysctl"
echo 1 >"$tmp/pressure"
export APPLE_SIM_QUIET=3 APPLE_SIM_POLL=0.1
unset KEEP_SIM
offs() { grep -c '^simctl shutdown all$' "$tmp/xcrun" 2>/dev/null || true; }
offs_are() { [[ "$(offs)" -eq "$1" ]]; }
late_gone() { ! pgrep -f "apple-slot-sim-off $tmp/" >/dev/null; }
step() { "$here/apple-slot" --sim "$@" 2>/dev/null; }

# Two steps in a row give one shutdown, after the quiet time, and the pending one does not hold the class.
step true; step true
[[ ! -e "$tmp/class" ]] || fail "the pending shutdown holds the class"
sleep 1
offs_are 0 || fail "shut down before the quiet time"
until_true offs_are 1
until_true late_gone

# A step within the quiet time cancels it, however long the step runs.
rm "$tmp/xcrun"
step true
step sleep 5
offs_are 0 || fail "shut down during a step"
until_true offs_are 1
until_true late_gone

# While another repo holds the class the due shutdown waits for it.
rm "$tmp/xcrun"
step true
hold
sleep 4
offs_are 0 || fail "shut down under another repo's job"
touch "$tmp/release"
until_true offs_are 1
until_true late_gone

# A wait for the class that runs out is asked again. The late process drops the caller's FACTORY_SLOT_WAIT_MS, so the
# wait is shortened in the stub itself.
rm "$tmp/xcrun"
export APPLE_SIM_QUIET=1
sed 's/:-60000/:-1000/' "$tmp/factory" >"$tmp/bin/factory"
step true
hold
: >"$tmp/names"
asked_twice() { [[ "$(grep -c '^basalt-native-lab-apple$' "$tmp/names")" -ge 2 ]]; }
until_true asked_twice
offs_are 0 || fail "shut down under another repo's job"
touch "$tmp/release"
until_true offs_are 1
until_true late_gone
cp "$tmp/factory" "$tmp/bin/factory"
export APPLE_SIM_QUIET=3

# Memory pressure shuts down at the end of the step.
rm "$tmp/xcrun"
echo 2 >"$tmp/pressure"
rc=0; step sh -c 'exit 7' || rc=$?
[[ $rc == 7 ]] || fail "sim step exit code $rc, want 7"
offs_are 1 || fail "pressure 2: $(offs) shutdowns at the end of the step"
until_true late_gone
echo 1 >"$tmp/pressure"

# A killed step still ends in a shutdown, also when nothing of it can run a trap.
for signal in TERM KILL; do
  rm "$tmp/xcrun"
  set -m # a process group of its own, to be killed whole
  "$here/apple-slot" --sim sh -c 'touch "$1/booted"; exec sleep 30' s "$tmp" 2>/dev/null &
  pid=$!
  set +m
  until_true test -e "$tmp/booted"
  kill -"$signal" -- "-$pid"
  wait "$pid" 2>/dev/null || true
  until_true offs_are 1
  until_true late_gone
  rm "$tmp/booted"
done

# KEEP_SIM=1 keeps the simulator, a pending shutdown included.
rm "$tmp/xcrun"
step true
KEEP_SIM=1 step true
until_true late_gone
offs_are 0 || fail "KEEP_SIM=1 shut down"

# A --sim step boots the simulator it uses, and a --sim step after it finds that one up. A nested step runs bare and claims
# nothing. A step without --sim that gets the class shuts a pending shutdown's simulators down first, so it finds none booted.
rm -f "$tmp/xcrun" "$tmp/booted"
printf '#!/bin/sh\necho "$*" >>"%s/xcrun"\ncase "$*" in "simctl boot "*) touch "%s/booted" ;; "simctl shutdown all") rm -f "%s/booted" ;; esac\n' "$tmp" "$tmp" "$tmp" >"$tmp/bin/xcrun"
booted() { [[ -e "$tmp/booted" ]]; }
step xcrun simctl boot iPhone
booted || fail "the --sim step did not boot a simulator"
step sh -c '"$1" true && [ -e "$2/booted" ]' s "$here/apple-slot" "$tmp" || fail "a nested bare step shut down the simulator of its --sim step"
offs_are 0 || fail "a nested bare step shut down: $(offs)"
step sh -c '[ -e "$1/booted" ] || exit 1' s "$tmp" || fail "a --sim step after a --sim step found no simulator up"
offs_are 0 || fail "a --sim step after a --sim step shut down: $(offs)"
"$here/apple-slot" sh -c '[ ! -e "$1/booted" ] || exit 1' s "$tmp" 2>/dev/null || fail "a bare Apple step after a --sim step found a simulator booted"
offs_are 1 || fail "a bare Apple step: $(offs) shutdowns, want 1"
[[ ! -e "$tmp/state/basalt-lab/sim-off" ]] || fail "a bare Apple step left its pending shutdown"
until_true late_gone
# KEEP_SIM=1 on a bare step leaves the simulator up; the pending shutdown of the --sim step before it runs as it did.
step xcrun simctl boot iPhone
KEEP_SIM=1 "$here/apple-slot" sh -c 'test -e "$1/booted"' s "$tmp" || fail "KEEP_SIM=1 on a bare step shut the simulator down"
offs_are 1 || fail "KEEP_SIM=1 on a bare step: $(offs) shutdowns"
until_true offs_are 2
until_true late_gone
rm -f "$tmp/xcrun" "$tmp/booted"

# Where there is no factory the shutdown is at the end of the step.
rm "$tmp/bin/factory"
PATH="$tmp/bin:/usr/bin:/bin:/usr/sbin" "$here/apple-slot" --sim true
offs_are 1 || fail "without factory: $(offs) shutdowns"

# Every mode puts scripts/xcode-shim in front of xcodebuild. The stub xcrun finds a stub xcodebuild that records its arguments.
printf '#!/bin/sh\necho "$*" >"%s/args"\n' "$tmp" >"$tmp/real-xcodebuild"
printf '#!/bin/sh\n[ "$1" != -f ] || echo "%s/real-xcodebuild"\n' "$tmp" >"$tmp/bin/xcrun"
cp "$tmp/factory" "$tmp/bin/factory"
chmod +x "$tmp/real-xcodebuild" "$tmp/bin/xcrun"
unset APPLE_JOBS
gives() { # <arguments xcodebuild should get> <apple-slot arguments…>
  local want="$1"
  shift
  "$here/apple-slot" "$@" 2>/dev/null || fail "apple-slot $* failed"
  [[ "$(cat "$tmp/args")" == "$want" ]] || fail "apple-slot $*: xcodebuild got '$(cat "$tmp/args")', want '$want'"
}
never="-collect-test-diagnostics never"
for mode in "" --build --sim; do
  gives "-jobs 4 -scheme A build" $mode xcodebuild -scheme A build
done
gives "-jobs 4 -scheme A build" sh -c 'exec xcodebuild -scheme A build' # a script that starts it itself
gives "-jobs 4 -scheme A" xcodebuild -scheme A # no action is a build
gives "-jobs 4 $never -scheme A test" xcodebuild -scheme A test
gives "-jobs 4 $never test-without-building -xctestrun x" xcodebuild test-without-building -xctestrun x
gives "$never -jobs 8 -scheme A test" xcodebuild -jobs 8 -scheme A test
gives "-jobs 4 -collect-test-diagnostics on-failure test" xcodebuild -collect-test-diagnostics on-failure test
gives "-jobs 4 -scheme test build" xcodebuild -scheme test build # a scheme of that name is no test
for call in "-version" "-list -project p" "-create-xcframework -output o" "-exportArchive -archivePath a" \
  "-showBuildSettings -scheme A" "-scheme A clean" "-exportArchive -exportPath build" "-create-xcframework -output test"; do
  # shellcheck disable=SC2086 # the words of one call
  gives "$call" xcodebuild $call
done
APPLE_JOBS=2 gives "-jobs 2 build" xcodebuild build
APPLE_JOBS=0 gives "-scheme A build" xcodebuild -scheme A build
APPLE_JOBS=0 gives "$never test" xcodebuild test

echo "apple-slot.test: ok"
