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
mac=""; if [[ \$3 == --mac ]]; then mac=1; set -- "\$1" "\$2" "\${@:4}"; fi
again=""; if [[ \$3 == --again ]]; then again=1; set -- "\$1" "\$2" "\${@:4}"; fi
name=\$4; shift 5
[[ -z "\$mac" ]] || echo "\$name" >>"$tmp/mac"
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
[[ "$(cat "$tmp/mac" 2>/dev/null)" == basalt-native-lab-build ]] || fail "a build did not ask for macOS (--mac): $(cat "$tmp/mac" 2>/dev/null)"
rc=0; FACTORY_SLOT_WAIT_MS=1000 "$here/apple-slot" --build "$here/apple-slot" touch "$tmp/nested" || rc=$?
[[ $rc == 75 && ! -e "$tmp/nested" ]] || fail "an Apple step inside a build went past the held class: exit $rc"
# A build and an Apple step both run again on a green tree: a later step reads what they leave behind.
for name in basalt-native-lab-apple basalt-native-lab-build; do
  grep -qx "$name" "$tmp/again" || fail "no --again for $name"
done
touch "$tmp/release"; wait

# The simulator is booted by bootstatus before a --sim step's command, and it stays up. xcrun is a fake: bootstatus -b boots (each
# boot is recorded in $tmp/boots), shutdown all shuts down, and the "booted" file is the state. sysctl gives the pressure level.
unset APPLE_SIM SWIFT_SIM KEEP_SIM
export APPLE_SIM_QUIET=3 APPLE_SIM_PRESSURE_QUIET=2 APPLE_SIM_POLL=0.1
echo 1 >"$tmp/pressure"
printf '#!/bin/sh\ncat "%s/pressure"\n' "$tmp" >"$tmp/bin/sysctl"
chmod +x "$tmp/bin/sysctl"
cat >"$tmp/bin/xcrun" <<FAKE
#!/bin/sh
echo "\$*" >>"$tmp/xcrun"
case "\$*" in
  "simctl bootstatus iPhone 17 -b") [ -e "$tmp/booted" ] || { touch "$tmp/booted"; echo boot >>"$tmp/boots"; } ;;
  "simctl shutdown all") rm -f "$tmp/booted" ;;
esac
FAKE
chmod +x "$tmp/bin/xcrun"
offs() { grep -c '^simctl shutdown all$' "$tmp/xcrun" 2>/dev/null || true; }
offs_are() { [[ "$(offs)" -eq "$1" ]]; }
boots() { grep -c . "$tmp/boots" 2>/dev/null || true; }
boots_are() { [[ "$(boots)" -eq "$1" ]]; }
booted() { [[ -e "$tmp/booted" ]]; }
late_gone() { ! pgrep -f "apple-slot-sim-off $tmp/" >/dev/null; }
step() { "$here/apple-slot" --sim "$@" 2>/dev/null; }

# Two steps in a row boot once and give one shutdown, after the quiet time, and the pending one does not hold the class.
rm -f "$tmp/xcrun" "$tmp/boots" "$tmp/booted"
step true; step true
boots_are 1 || fail "two --sim steps at level 1 booted $(boots) times"
[[ ! -e "$tmp/class" ]] || fail "the pending shutdown holds the class"
sleep 1
offs_are 0 || fail "shut down before the quiet time"
until_true offs_are 1
until_true late_gone
! booted || fail "the late shutdown left the simulator booted"

# A step within the quiet time cancels it, however long the step runs.
rm -f "$tmp/xcrun"
step true
step sleep 5
offs_are 0 || fail "shut down during a step"
until_true offs_are 1
until_true late_gone

# While another repo holds the class the due shutdown waits for it.
rm -f "$tmp/xcrun"
step true
hold
sleep 4
offs_are 0 || fail "shut down under another repo's job"
touch "$tmp/release"
until_true offs_are 1
until_true late_gone

# A wait for the class that runs out is asked again. The late process drops the caller's FACTORY_SLOT_WAIT_MS, so the
# wait is shortened in the stub itself.
rm -f "$tmp/xcrun"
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

# The same two steps at memory pressure level 2: one boot, and the shutdown comes after APPLE_SIM_PRESSURE_QUIET, not at once.
echo 2 >"$tmp/pressure"
rm -f "$tmp/xcrun" "$tmp/boots" "$tmp/booted"
step true; step true
boots_are 1 || fail "two --sim steps at level 2 booted $(boots) times"
offs_are 0 || fail "level 2: a --sim step shut its simulator down at once"
until_true offs_are 1
until_true late_gone

# A step without --sim leaves a pending shutdown alone at level 1, and the shutdown still runs at its time.
echo 1 >"$tmp/pressure"
rm -f "$tmp/xcrun"
step true
"$here/apple-slot" sh -c 'test -e "$1/booted"' s "$tmp" 2>/dev/null || fail "a bare step at level 1 found no simulator up"
offs_are 0 || fail "a bare step at level 1 shut the simulator down"
[[ -e "$tmp/state/basalt-lab/sim-off" ]] || fail "a bare step at level 1 dropped the pending shutdown"
until_true offs_are 1
until_true late_gone

# At level 2 a step without --sim shuts the pending simulator down before it runs, and the late shutdown does not run again.
echo 2 >"$tmp/pressure"
rm -f "$tmp/xcrun"
step true
"$here/apple-slot" sh -c '[ ! -e "$1/booted" ] || exit 1' s "$tmp" 2>/dev/null || fail "a bare step at level 2 found the simulator up"
offs_are 1 || fail "a bare step at level 2: $(offs) shutdowns, want 1"
[[ ! -e "$tmp/state/basalt-lab/sim-off" ]] || fail "a bare step at level 2 left its pending shutdown"
until_true late_gone
offs_are 1 || fail "a second shutdown ran after a bare step at level 2: $(offs)"
echo 1 >"$tmp/pressure"

# A killed step still ends in a shutdown, also when nothing of it can run a trap.
for signal in TERM KILL; do
  rm -f "$tmp/xcrun"
  set -m # a process group of its own, to be killed whole
  "$here/apple-slot" --sim sh -c 'touch "$1/booted"; exec sleep 30' s "$tmp" 2>/dev/null &
  pid=$!
  set +m
  until_true test -e "$tmp/booted"
  kill -"$signal" -- "-$pid"
  wait "$pid" 2>/dev/null || true
  until_true offs_are 1
  until_true late_gone
  rm -f "$tmp/booted"
done

# KEEP_SIM=1 keeps the simulator, a pending shutdown included.
rm -f "$tmp/xcrun"
step true
KEEP_SIM=1 step true
until_true late_gone
offs_are 0 || fail "KEEP_SIM=1 shut down"

# --alone shuts every simulator down before its step: a pending one, and a booted one that no step armed, at any pressure
# level and with KEEP_SIM=1 too.
rm -f "$tmp/xcrun"
step true
"$here/apple-slot" --alone sh -c '[ ! -e "$1/booted" ] || exit 1' s "$tmp" 2>/dev/null || fail "--alone found the simulator booted"
offs_are 1 || fail "--alone: $(offs) shutdowns, want 1"
[[ ! -e "$tmp/state/basalt-lab/sim-off" ]] || fail "--alone left the pending shutdown"
sleep 4
offs_are 1 || fail "--alone: a second shutdown ran: $(offs)"
until_true late_gone
echo 2 >"$tmp/pressure"
rm -f "$tmp/xcrun" "$tmp/booted"
"$here/apple-slot" sh -c 'xcrun simctl bootstatus "iPhone 17" -b' 2>/dev/null
booted || fail "the test's simulator did not boot"
KEEP_SIM=1 "$here/apple-slot" --alone sh -c '[ ! -e "$1/booted" ] || exit 1' s "$tmp" 2>/dev/null || fail "--alone with KEEP_SIM=1 found the simulator booted"
offs_are 1 || fail "--alone with KEEP_SIM=1: $(offs) shutdowns, want 1"
echo 1 >"$tmp/pressure"
rc=0; "$here/apple-slot" --alone --sim true 2>/dev/null || rc=$?
[[ $rc == 2 ]] || fail "--alone --sim exit $rc, want 2"

# Memory pressure at the end of a --sim step arms the shorter late shutdown, not an immediate one.
rm -f "$tmp/xcrun" "$tmp/booted"
echo 2 >"$tmp/pressure"
rc=0; step sh -c 'exit 7' || rc=$?
[[ $rc == 7 ]] || fail "sim step exit code $rc, want 7"
offs_are 0 || fail "pressure 2: shut down at the end of the step: $(offs)"
until_true offs_are 1
until_true late_gone
echo 1 >"$tmp/pressure"

# Where there is no factory the shutdown is at the end of the step.
rm -f "$tmp/xcrun"
rm "$tmp/bin/factory"
PATH="$tmp/bin:/usr/bin:/bin:/usr/sbin" "$here/apple-slot" --sim true
offs_are 1 || fail "without factory: $(offs) shutdowns"
cp "$tmp/factory" "$tmp/bin/factory"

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

# Every mode caps cargo and CMake as it does xcodebuild: four by default, a caller's own value stays, none with APPLE_JOBS=0.
unset CARGO_BUILD_JOBS CMAKE_BUILD_PARALLEL_LEVEL
caps() { # <"cargo cmake" the step should see> <apple-slot mode…>
  local want="$1" got
  shift
  # shellcheck disable=SC2016
  got="$("$here/apple-slot" "$@" sh -c 'echo "${CARGO_BUILD_JOBS-none} ${CMAKE_BUILD_PARALLEL_LEVEL-none}"' 2>/dev/null)" ||
    fail "apple-slot $*: the caps step failed"
  [[ "$got" == "$want" ]] || fail "apple-slot $*: the step saw '$got', want '$want'"
}
for mode in "" --build --sim --alone; do
  # shellcheck disable=SC2086 # no word for the bare mode
  caps "4 4" $mode
  # shellcheck disable=SC2086
  CARGO_BUILD_JOBS=7 CMAKE_BUILD_PARALLEL_LEVEL=9 caps "7 9" $mode
  # shellcheck disable=SC2086
  APPLE_JOBS=0 caps "none none" $mode
done
APPLE_JOBS=2 caps "2 2"

echo "apple-slot.test: ok"
