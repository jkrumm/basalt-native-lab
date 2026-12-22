#!/usr/bin/env bash
# Hermetic: a stub gh serves fixtures shaped like the hosted runs of 2026-12-22 and records a re-run.
set -euo pipefail

script="$(cd "$(dirname "$0")" && pwd)/rerun-unacquired.sh"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir "$tmp/bin"
cat >"$tmp/bin/gh" <<'STUB'
#!/usr/bin/env bash
case "$1 $2" in
  "run rerun") echo "$*" >>"$FIX/rerun" ;;
  "api "*/annotations) cat "$FIX/ann-$(basename "$(dirname "$2")")" ;;
  "api "*/jobs*) cat "$FIX/jobs" ;;
  "api "*) cat "$FIX/run" ;;
esac
STUB
chmod +x "$tmp/bin/gh"

lost='[{"message":"The job was not acquired by Runner of type hosted even after multiple attempts"}]'
real='[{"message":"Process completed with exit code 2."}]'
unacquired='{"id":1,"name":"tauri-crate","conclusion":"cancelled","runner_id":0,"steps":[]}'
failed='{"id":2,"name":"tauri-web","conclusion":"failure","runner_id":7,"steps":[{"name":"make"}]}'
passed='{"id":3,"name":"tauri-web","conclusion":"success","runner_id":8,"steps":[{"name":"make"}]}'

# check <case> <want: rerun|none> <attempt> <annotation of job 1> <job>...
check() {
  local name=$1 want=$2 attempt=$3 ann=$4
  local conclusion=${CONCLUSION:-failure}
  shift 4
  export FIX="$tmp/$name"
  mkdir "$FIX"
  echo "{\"run_attempt\":$attempt,\"conclusion\":\"$conclusion\"}" >"$FIX/run"
  echo "{\"jobs\":[$(IFS=,; echo "$*")]}" >"$FIX/jobs"
  echo "$ann" >"$FIX/ann-1"
  echo "$real" >"$FIX/ann-2"
  PATH="$tmp/bin:$PATH" "$script" o/r 9 >"$FIX/out"
  local got=none
  [ ! -f "$FIX/rerun" ] || got=rerun
  [ "$got" = "$want" ] || { echo "rerun-unacquired.test: $name: want $want, got $got: $(cat "$FIX/out")" >&2; exit 1; }
}

check unacquired rerun 1 "$lost" "$unacquired"
check unacquired-beside-pass rerun 1 "$lost" "$unacquired" "$passed"
check second-attempt none 2 "$lost" "$unacquired"
check failed-step none 1 "$lost" "$failed"
check mixed none 1 "$lost" "$unacquired" "$failed"
check other-reason none 1 "$real" "$unacquired"
CONCLUSION=startup_failure check startup-failure rerun 1 "$lost" "$unacquired"
CONCLUSION=startup_failure check startup-failed-step none 1 "$lost" "$failed"
# Stopped by the job-ran guard alone: the annotation would let it through.
check ran-despite-annotation none 1 "$lost" '{"id":1,"name":"tauri-web","conclusion":"failure","runner_id":7,"steps":[{"name":"make"}]}'
echo "rerun-unacquired.test: ok"
