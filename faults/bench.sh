#!/usr/bin/env bash
# bench.sh <stack> <Fnn> | bench.sh <stack> drop: the finder's copy at /tmp/lab-fault-find-<stack>, one commit, no history,
# build caches kept from fault to fault.
set -euo pipefail
stack="$1" f="$2" slot="${3:-a}" h="$HOME/BasaltLab/faults" main="$HOME/SourceRoot/basalt-native-lab" base=91b2bec5bc722687719e1b47096d2211e5c08ec7
b="/tmp/lab-fault-find-$stack-$slot"
unmount() { if [ -d "$b-home/vol" ]; then hdiutil detach -quiet "$b-home/vol" 2>/dev/null || true; fi; }
if [ "$f" = drop ]; then unmount; rm -rf "$b" "$b-home"; exit 0; fi
mkdir -p "$b"
if [ -d "$b/.git" ]; then git -C "$b" reset -q --hard; git -C "$b" clean -qfd; git -C "$b" ls-files -z | (cd "$b" && xargs -0 rm -f); rm -rf "$b/.git"; fi
unmount; rm -rf "$b-home"
git -C "$main" archive "$base" | tar -x -C "$b"
if [ "$f" = F03 ]; then p="$h/patches/rune/F03.patch"; else p="$h/patches/$stack/$f.patch"; fi
[ -f "$p" ] && (cd "$b" && git apply "$p")
git -C "$b" init -q
git -C "$b" add -A
git -C "$b" -c user.name=lab -c user.email=lab@example.com commit -qm "Basalt Lab"
(cd "$b" && git ls-files -z | xargs -0 touch -h)
if [ -f "$h/patches/$stack/$f.env.sh" ]; then mkdir -p "$b-home"; (cd "$b" && bash "$h/patches/$stack/$f.env.sh" "$b-home" >"/tmp/lab-fault-env-$stack-$slot.log" 2>&1) || { cat "/tmp/lab-fault-env-$stack-$slot.log" >&2; exit 1; }; echo "env: $b-home"; fi
echo "$b"
