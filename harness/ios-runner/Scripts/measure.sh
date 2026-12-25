#!/usr/bin/env bash
# The phone lane of `make measure` (docs/PROTOCOL.md sections 1 to 3): interleaved rounds over the iPhone arms, the run gates
# on the host, the three positive controls per arm. Run it inside the Apple slot (make measure LANE=phone ...).
#   measure.sh --campaign C --arms <ids|all|none> [--rounds N] [--results DIR]
# A phone that is away (or that goes away mid-run) is "pending" with the reason on every cell, never a failed row: exit 0.
# A cell whose scenario file is missing from spec/scenarios, whose arm does not place a target the scenario needs, or whose
# arm reports no value, stays pending too. An arm the phone does not hold at the campaign's content is pending before round 1.
# A hello twin has only the cells of the steps it plays. After the rounds and controls each full arm gets one pass for the
# rating's frames (../frames.json).
# Exit: 0 done or pending, 1 a harness fault, 2 usage.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$here/../../.." && pwd)"
cd "$root"
# shellcheck source=../../../scripts/lab-env.sh
source scripts/lab-env.sh

campaign="" arms_arg="" rounds=20 results="${RESULTS:-results}"
while [[ $# -gt 0 ]]; do
  case "$1" in
    --campaign) campaign="$2"; shift 2 ;;
    --arms) arms_arg="$2"; shift 2 ;;
    --rounds) rounds="$2"; shift 2 ;;
    --results) results="$2"; shift 2 ;;
    *) echo "measure: unknown argument $1" >&2; exit 2 ;;
  esac
done
[[ -n "$campaign" && -n "$arms_arg" ]] || { echo "usage: measure.sh --campaign C --arms <ids|all|none> [--rounds N]" >&2; exit 2; }
[[ "$rounds" =~ ^[0-9]+$ && "$rounds" -ge 1 ]] || { echo "measure: --rounds is a positive number" >&2; exit 2; }

lane=phone
# scenario | the KPIs its run reports | runs per arm (PROTOCOL.md section 3, Repeats) | 1 = record Animation Hitches
cells=(
  "s01|cold-start,tti|20|0"
  "s02|warm-start|20|0"
  "s03|idle-cpu,idle-mem|5|0"
  "s04|scroll-p95,hitch-ratio|10|1"
  "s05|mem-10k|5|0"
  "s07|mem-retained|5|0"
  "s09|key-to-screen|10|0"
)
# control | scenario | the KPI it guards
controls=(
  "stall|s04|hitch-ratio"
  "ballast|s05|mem-10k"
  "input-delay|s09|key-to-screen"
)

sampler() {
  if [[ -n "${SAMPLER:-}" ]]; then "$SAMPLER" "$@"; else cargo run --quiet --locked --manifest-path "$root/harness/sampler/Cargo.toml" -- "$@"; fi
}

work="$(mktemp -d "${TMPDIR:-/tmp}/lab-measure.XXXXXX")"
trap 'rm -rf "$work"' EXIT

arms=()
case "$arms_arg" in
  none) ;;
  all) while IFS= read -r a; do arms+=("$a"); done < <(scripts/arms.sh ids ios) ;;
  *)
    known="$(scripts/arms.sh ids ios)"
    for a in ${arms_arg//,/ }; do
      grep -qx -- "$a" <<<"$known" || { echo "measure: $a is not an iPhone arm (scripts/arms.sh ids ios)" >&2; exit 2; }
      arms+=("$a")
    done
    ;;
esac

scenario_file() { # <sNN>: the one spec/scenarios/sNN-*.json, or nothing
  local f
  for f in spec/scenarios/"$1"-*.json; do [[ -f "$f" ]] && { printf '%s\n' "$f"; return; }; done
  return 0
}

twin() { [[ -n "$(scripts/arms.sh field "$1" hello_of)" ]]; }

# The KPIs of one cell the arm can have, as a csv: all of them, or for a hello twin those of the steps it plays.
cell_kpis() { # <arm> <sNN> <kpis csv>
  local file played k out=""
  file="$(scenario_file "$2")"
  if ! twin "$1" || [[ -z "$file" ]]; then echo "$3"; return; fi
  played=" $(python3 -I "$here/translate.py" --kpis "$file" "$(scripts/arms.sh file "$1")") "
  for k in ${3//,/ }; do [[ "$played" != *" $k "* ]] || out="${out:+$out,}$k"; done
  echo "$out"
}

kpis_of_arm() { # <arm>
  local c scn kpis rest list
  for c in "${cells[@]}"; do
    IFS='|' read -r scn kpis rest <<<"$c"
    list="$(cell_kpis "$1" "$scn" "$kpis")"
    [[ -z "$list" ]] || tr ',' '\n' <<<"$list"
  done
}

env_id="phone-$(date -u +%Y%m%dT%H%M%SZ)"
env_file="$results/$campaign/env/$env_id.json"
mark() { # <arm> <kpi> <status> <reason>
  sampler record --campaign "$campaign" --lane "$lane" --arm "$1" --kpi "$2" --env "$env_id" --status "$3" --reason "$4" --results "$results" >/dev/null
}
mark_cells() { # <arm> <status> <reason> [<kpis csv>]: every phone KPI of the arm, or just those
  local k
  for k in $(if [[ -n "${4:-}" ]]; then tr ',' ' ' <<<"$4"; else kpis_of_arm "$1"; fi); do mark "$1" "$k" "$2" "$3"; done
}
lane_file() { # <status> <reason>
  mkdir -p "$results/$campaign/$lane"
  jq -n --arg status "$1" --arg reason "$2" --arg campaign "$campaign" --arg env "$env_id" \
    --argjson arms "$(printf '%s\n' ${arms[@]+"${arms[@]}"} | jq -R . | jq -cs 'map(select(. != ""))')" \
    --argjson frames "$(printf '%s\n' ${frames_missing[@]+"${frames_missing[@]}"} | jq -R . | jq -cs 'map(select(. != ""))')" \
    '{lane: "phone", campaign: $campaign, status: $status, reason: $reason, arms: $arms, env: $env, frames_missing: $frames}' \
    >"$results/$campaign/$lane/lane.json"
}

frames_missing=()
status="$(scripts/ios-device.sh status || true)"
if [[ "$status" == reachable ]]; then
  sampler env --out "$env_file" --set "hw_model=$(scripts/ios-device.sh product)" --set display=null >/dev/null
else
  sampler env --out "$env_file" >/dev/null
  reason="${status#away: }"
  for arm in ${arms[@]+"${arms[@]}"}; do mark_cells "$arm" pending "$reason"; done
  lane_file pending "$reason"
  echo "measure: lane phone pending: $reason"
  exit 0
fi

# From here on the phone answered at least once. gone() turns a vanished phone into pending for what is left.
away=""
gone() { away="$1"; echo "measure: phone away: $1" >&2; }

gates_ok() { # a failed gate is retried once after a pause; the last exit (3 is a gate) is returned
  local _ rc=0
  for _ in 1 2; do
    rc=0
    sampler gates --exclude-pid $$ --env "$env_file" >/dev/null 2>"$work/gate.err" || rc=$?
    (( rc != 0 )) || return 0
    sleep "${LAB_GATE_PAUSE:-10}"
  done
  return "$rc"
}

# Why the phone's install of an arm is not the campaign's, or nothing. devicectl names an app's version only, so the LabSha
# is the one scripts/ios-deploy.sh recorded when it installed that version.
stale() { # <arm> <apps json>
  local bundle have want sha dir rc=0 log="${XDG_STATE_HOME:-$HOME/.local/state}/basalt-lab/deploy-ios.jsonl"
  bundle="$(scripts/arms.sh bundle "$1")"
  if ! have="$(jq -r --arg b "$bundle" '[.result.apps[] | select(.bundleIdentifier == $b)] | first | .version // ""' "$2")"; then
    echo "the phone's app list could not be read"
    return
  fi
  want="$(scripts/arms.sh version "$1")"
  if [[ -z "$have" ]]; then echo "not installed on the phone (make deploy)"; return; fi
  if [[ "$have" != "$want" ]]; then echo "the phone holds $have, the campaign is at $want (make deploy)"; return; fi
  sha=""
  if [[ -f "$log" ]] && ! sha="$(jq -rs --arg a "$1" --arg v "$have" '[.[] | select(.arm == $a and .version == $v and .result == "installed")] | last | .labsha // ""' "$log")"; then
    echo "$log could not be read"
    return
  fi
  if [[ -z "$sha" ]]; then echo "no LabSha recorded for the installed $have (make deploy)"; return; fi
  dir="$(scripts/arms.sh dir "$1")"
  git diff --quiet "$sha" HEAD -- "arms/${dir%%/*}" core tokens || rc=$?
  case "$rc" in
    0) ;;
    1) echo "the installed LabSha $sha differs from the campaign's $(scripts/arms.sh sha) in arms/${dir%%/*}, core or tokens (FORCE=1 make deploy)" ;;
    *) echo "git could not compare the installed LabSha $sha with HEAD (exit $rc)" ;;
  esac
}

# One run of one scenario on one arm. Leaves the run directory in $work/last. Returns 0 ran, 3 pending (reason in $work/why),
# 4 phone away, 5 rejected by a gate, 6 the runner failed twice.
run_scenario() { # <arm> <scenario id, or frames-light|frames-dark> <scroll 0|1> <control or empty> <tag>
  local arm="$1" scn="$2" scroll="$3" control="$4" file armfile played bundle out rc args
  if [[ "$scn" == frames-* ]]; then
    file="$work/$scn-steps.json"
    sed "s/SCHEME/${scn#frames-}/g" "$here/../frames.json" >"$file"
  else
    file="$(scenario_file "$scn")"
  fi
  if [[ -z "$file" ]]; then echo "scenario $scn is not in spec/scenarios yet (nl-harness-labdrive)" >"$work/why"; return 3; fi
  armfile="$(scripts/arms.sh file "$arm")"
  played="$work/$scn.json"
  rc=0
  python3 -I "$here/translate.py" "$file" "$armfile" >"$played" 2>"$work/translate.err" || rc=$?
  if (( rc != 0 )); then
    tail -n 1 "$work/translate.err" >"$work/why"
    [[ "$rc" == 3 ]] && return 3
    return 6
  fi
  bundle="$(scripts/arms.sh field "$arm" bundle_id)"
  # The frames are pictures, not a measurement: no gates. A tag that is not campaign-<n> is a snapshot, which keeps a run
  # whose gate failed and writes the gate on its lines (as the Mac driver does); an official one rejects it.
  gate_failed=""
  rc=0
  [[ "$scn" == frames-* ]] || gates_ok || rc=$?
  if (( rc == 3 )) && ! [[ "$campaign" =~ ^campaign-[0-9]+$ ]]; then
    gate_failed="$(tail -n 1 "$work/gate.err")"
    echo "measure: $arm $scn $5: kept with a failed gate (snapshot): $gate_failed" >&2
  elif (( rc != 0 )); then
    echo "gate: $(tail -n 1 "$work/gate.err")" >"$work/why"
    return 5
  fi
  out="$work/last"
  args=(--bundle "$bundle" --scenario "$played" --out "$out")
  [[ -z "$control" ]] || args+=(--control "$control")
  (( scroll )) && args+=(--hitches)
  for _ in 1 2; do
    rc=0
    "$here/run.sh" play "${args[@]}" 2>"$work/play.err" || rc=$?
    [[ "$rc" == 0 ]] && return 0
    [[ "$rc" == 4 ]] && { echo "$(tail -n 1 "$work/play.err")" >"$work/why"; return 4; }
    if [[ "$rc" == 5 ]]; then echo "$arm $scn $5: $(tail -n 1 "$work/play.err")" >"$work/why"; return 6; fi
  done
  echo "the runner failed twice for $arm $scn $5: $(tail -n 1 "$work/play.err")" >"$work/why"
  return 6
}

# What the arm's port wrote (Documents/lab/results.jsonl), as one JSON object per line: its timestamps, on the clock of
# ops.json.
port_lines() { find "$work/last" -name results.jsonl -path '*lab*' -exec cat {} + 2>/dev/null || true; }

median_of() { jq -s -r '(.[0].value // (.[0].samples | sort | .[(length / 2 | floor)])) // empty'; }

# The memory KPIs of the run, from the footprint the port samples (Documents/lab-footprint.jsonl): the last sample before the
# run's last op ended (a memory scenario ends with its KPI's settle), taken on the phone's clock, which ops.json shares.
# Nothing when the file has no sample within 3 s of that end. mem-10k adds the peak; mem-retained subtracts the round's idle-mem.
footprint_line() { # <arm> <kpi>
  local idle=null
  [[ -f "$work/last/lab-footprint.jsonl" && -f "$work/last/ops.json" ]] || return 0
  if [[ "$2" == mem-retained ]]; then
    [[ -f "$work/base-$1-idle-mem" ]] || { echo "measure: no idle-mem of $1 in this round to subtract" >&2; return 0; }
    idle="$(cat "$work/base-$1-idle-mem")"
  fi
  jq -s -c --arg k "$2" --argjson idle "$idle" --slurpfile ops "$work/last/ops.json" '
    def r: . * 10 | round / 10;
    $ops[0].launch_ms[0] as $from | $ops[0].ops[-1].t1_ms as $to
    | map(select(.t >= $from and .t <= $to))
    | select(length > 0 and $to - .[-1].t <= 3000)
    | .[-1].mib as $end
    | {kpi: $k, unit: "MiB"} + (
        if $k == "mem-10k" then {samples: [$end, (map(.mib) | max)], value: $end}
        elif $k == "mem-retained" then {samples: [$end - $idle | r]}
        else {samples: [$end]} end)' "$work/last/lab-footprint.jsonl"
}

# idle-cpu: the app's CPU time over the cpu op's wait, in percent of one core, from XCTCPUMetric in the result bundle.
# Nothing when the run has no such op or the bundle holds no one CPU Time value.
cpu_line() {
  [[ -f "$work/last/metrics.json" && -f "$work/last/ops.json" ]] || return 0
  jq -c --slurpfile ops "$work/last/ops.json" '
    [.[].testRuns[].metrics[]
     | select((.identifier | startswith("com.apple.dt.XCTMetric_CPU")) and (.identifier | endswith(".time")) and .unitOfMeasurement == "s")
     | .measurements[]] as $seconds
    | ([$ops[0].ops[] | select(.op == "cpu")][0]) as $op
    | select(($seconds | length) == 1 and $op != null)
    | {kpi: "idle-cpu", unit: "%", samples: [$seconds[0] / (($op.t1_ms - $op.t0_ms) / 1000) * 10000 | round / 100]}' "$work/last/metrics.json"
}

# The timing KPIs of the run, from the port's stamps and the runner's op times. Nothing when a stamp is missing.
#   cold-start, warm-start  first lab.ready - exec
#   tti                     first lab.presented after the first scripted tap or key - first lab.ready
#   key-to-screen           per typed key: first lab.presented before the next key - the key's time
# Any other KPI is a run line the port wrote itself.
port_line() { # <kpi>
  case "$1" in
    cold-start | warm-start | tti | key-to-screen) ;;
    *) port_lines | jq -c --arg k "$1" 'select(.kpi == $k)' | head -n 1; return ;;
  esac
  [[ -f "$work/last/ops.json" ]] || return 0
  port_lines | jq -s -c --arg k "$1" --slurpfile ops "$work/last/ops.json" '
    def r: . * 10 | round / 10;
    def at($name): map(select(.signpost == $name) | .t);
    at("exec")[0] as $exec | at("lab.ready")[0] as $ready | at("lab.presented") as $shown
    | (if $k == "tti" then
         ([$ops[0].ops[] | select(.op == "tap" or .op == "key") | .t0_ms][0]) as $input
         | select($ready != null and $input != null)
         | [first($shown[] | select(. >= $input)) - $ready]
       elif $k == "key-to-screen" then
         [$ops[0].ops[] | select(.keys) | . as $op | range(.keys | length) as $i
          | $op.keys[$i] as $key | ($op.keys[$i + 1] // $op.t1_ms) as $next
          | first($shown[] | select(. >= $key and . < $next)) - $key]
       else
         select($exec != null and $ready != null) | [$ready - $exec]
       end) as $samples
    | select($samples | length > 0)
    | {kpi: $k, unit: "ms", samples: ($samples | map(r))}'
}

# The stalls the port stamped inside the window the hitch table counts. Nothing when none was stamped: a control that
# forced nothing would pass against a hitch-free run.
stalls_forced() {
  [[ -f "$work/last/ops.json" ]] || return 0
  port_lines | jq -s --slurpfile ops "$work/last/ops.json" '
    $ops[0] as $o
    | ($o.marks["scroll-start"] // $o.ops[0].t0_ms) as $from | ($o.marks["scroll-end"] // $o.ops[-1].t1_ms) as $to
    | map(select(.signpost == "lab.stall" and .t >= $from and .t <= $to)) | length | select(. > 0)'
}

# Record what a run reported for these KPIs. <mode> plain records runs, control keeps the readings for the verdict.
ingest() { # <arm> <kpis csv> <warmup 0|1> <mode>
  local arm="$1" kpis="$2" warm="$3" mode="$4" kpi line value flags
  for kpi in ${kpis//,/ }; do
    [[ "$kpi" == hitch-ratio ]] && continue
    case "$kpi" in
      idle-cpu) line="$(cpu_line)" ;;
      idle-mem | mem-10k | mem-retained) line="$(footprint_line "$arm" "$kpi")" ;;
      *) line="$(port_line "$kpi")" ;;
    esac
    if [[ -z "$line" ]]; then echo "measure: $arm reported no $kpi" >&2; continue; fi
    value="$(median_of <<<"$line")"
    if [[ "$mode" == control ]]; then
      printf '%s\n' "$value" >"$work/ctl-$arm-$kpi"
      continue
    fi
    printf '%s\n' "$value" >"$work/base-$arm-$kpi"
    flags=()
    [[ -z "$gate_failed" ]] || flags+=("--gate-failed=$gate_failed")
    (( warm )) && flags+=(--warmup)
    jq -e 'has("value")' <<<"$line" >/dev/null && flags+=(--value "$(jq -r .value <<<"$line")")
    sampler record --campaign "$campaign" --lane "$lane" --arm "$arm" --kpi "$kpi" --env "$env_id" --results "$results" \
      --unit "$(jq -r '.unit // empty' <<<"$line")" --samples "$(jq -c '.samples // []' <<<"$line")" \
      ${flags[@]+"${flags[@]}"} >/dev/null
  done
  if [[ ",$kpis," == *,hitch-ratio,* && -f "$work/last/hitches.json" ]]; then
    if [[ "$mode" == control ]]; then
      jq -r .events "$work/last/hitches.json" >"$work/ctl-$arm-hitch-ratio"
    else
      sampler record --campaign "$campaign" --lane "$lane" --arm "$arm" --kpi hitch-ratio --env "$env_id" --results "$results" \
        ${gate_failed:+"--gate-failed=$gate_failed"} --unit ms/s --samples "$(jq -c .durations "$work/last/hitches.json")" --value "$(jq -r .ratio "$work/last/hitches.json")" >/dev/null
    fi
  fi
}

# The runner's snap frames of the run, kept beside the results: results/<campaign>/frames/phone/<arm>/<scenario>-<name>.png.
save_frames() { # <arm> <scenario id>
  local f dir="$results/$campaign/frames/$lane/$1"
  for f in "$work"/last/frames/*.png; do
    [[ -f "$f" ]] || continue
    mkdir -p "$dir"
    cp "$f" "$dir/$2-$(basename "$f")"
  done
}

# Park a failed run on the cell: a gate twice is a rejected run, a vanished phone is pending, a broken runner is "not run".
settle() { # <rc> <arm> <kpis csv>
  local why
  why="$(cat "$work/why" 2>/dev/null || true)"
  case "$1" in
    3) mark_cells "$2" pending "$why" "$3" ;;
    4) gone "$why"; mark_cells "$2" pending "$why" "$3" ;;
    5) for k in ${3//,/ }; do sampler record --campaign "$campaign" --lane "$lane" --arm "$2" --kpi "$k" --env "$env_id" --results "$results" --rejected --reason "$why" >/dev/null; done ;;
    *) mark_cells "$2" "not run" "$why" "$3" ;;
  esac
}

# The arms the phone holds as the campaign has them; the others are pending before anything is measured.
run_arms=()
if (( ${#arms[@]} > 0 )); then
  apps="${LAB_IOS_APPS_JSON:-}"
  if [[ -z "$apps" ]]; then
    apps="$work/apps.json"
    xcrun devicectl device info apps --device "$(scripts/ios-device.sh id)" --timeout 60 --quiet --json-output "$apps" >/dev/null 2>&1 \
      || gone "devicectl could not list the phone's apps"
  fi
  for arm in "${arms[@]}"; do
    why="${away:-$(stale "$arm" "$apps")}"
    if [[ -z "$why" ]]; then run_arms+=("$arm"); continue; fi
    echo "measure: $arm pending: $why" >&2
    mark_cells "$arm" pending "$why"
  done
fi

if (( ${#run_arms[@]} > 0 )); then
  "$here/run.sh" build
  for ((round = 1; round <= rounds; round++)); do
    for arm in "${run_arms[@]}"; do
      rm -f "$work/base-$arm-idle-mem" # mem-retained subtracts this round's idle-mem only
      for c in "${cells[@]}"; do
        [[ -z "$away" ]] || break 3
        IFS='|' read -r scn kpis repeats scroll <<<"$c"
        (( round <= repeats )) || continue
        kpis="$(cell_kpis "$arm" "$scn" "$kpis")"
        [[ -n "$kpis" ]] || continue
        rc=0
        run_scenario "$arm" "$scn" "$scroll" "" "round $round" || rc=$?
        if (( rc != 0 )); then settle "$rc" "$arm" "$kpis"; continue; fi
        warm=0
        if [[ "$scn" == s01 || "$scn" == s02 ]] && (( round <= 2 )); then warm=1; fi
        ingest "$arm" "$kpis" "$warm" plain
        save_frames "$arm" "$scn"
      done
    done
  done

  for arm in "${run_arms[@]}"; do
    for c in "${controls[@]}"; do
      [[ -z "$away" ]] || break 2
      IFS='|' read -r kind scn kpi <<<"$c"
      [[ -n "$(cell_kpis "$arm" "$scn" "$kpi")" ]] || continue
      scroll=0
      [[ "$kind" == stall ]] && scroll=1
      rc=0
      run_scenario "$arm" "$scn" "$scroll" "$kind" "control $kind" || rc=$?
      if (( rc != 0 )); then echo "measure: control $kind of $arm not run: $(cat "$work/why")" >&2; continue; fi
      ingest "$arm" "$kpi" 0 control
      if [[ ! -f "$work/ctl-$arm-$kpi" ]]; then continue; fi
      observed="$(cat "$work/ctl-$arm-$kpi")"
      case "$kind" in
        stall)
          expected="$(stalls_forced)"
          [[ -n "$expected" ]] || { echo "measure: $arm stamped no forced stall" >&2; continue; }
          sampler control --campaign "$campaign" --lane "$lane" --arm "$arm" --kind stall --expected "$expected" --observed "$observed" \
            --env "$env_id" --results "$results" ;;
        *)
          [[ -f "$work/base-$arm-$kpi" ]] || { echo "measure: no plain $kpi of $arm to judge control $kind against" >&2; continue; }
          sampler control --campaign "$campaign" --lane "$lane" --arm "$arm" --kind "$kind" --baseline "$(cat "$work/base-$arm-$kpi")" \
            --observed "$observed" --env "$env_id" --results "$results" ;;
      esac
    done
  done

  # The rating's frames, named as the Mac's: frames/phone/<arm>/<screen>-<scheme>.png. A hello twin has no screens. One
  # launch per scheme: the Theme targets are read off the screen as --lab-goto opens it, not as a tab does.
  for arm in "${run_arms[@]}"; do
    if twin "$arm"; then continue; fi
    dir="$results/$campaign/frames/$lane/$arm"
    for scheme in light dark; do
      [[ -z "$away" ]] || break 2
      rc=0
      run_scenario "$arm" "frames-$scheme" 0 "" "frames" || rc=$?
      if (( rc != 0 )); then
        why="$(cat "$work/why" 2>/dev/null || true)"
        (( rc != 4 )) || gone "$why"
        frames_missing+=("$arm $scheme: $why")
        echo "measure: no $scheme frames of $arm: $why" >&2
        continue
      fi
      mkdir -p "$dir"
      for screen in theme photos board reader; do
        f="$work/last/frames/$screen-$scheme.png"
        if [[ -f "$f" ]]; then cp "$f" "$dir/"; else frames_missing+=("$arm $scheme: $screen not taken"); fi
      done
    done
    # A scheme tap that missed leaves the same picture twice: the Board's content does not change on its own.
    if cmp -s "$dir/board-light.png" "$dir/board-dark.png"; then
      frames_missing+=("$arm: light and dark are the same picture, the scheme was not set")
      echo "measure: $arm: light and dark frames are the same, the scheme was not set" >&2
    fi
  done
fi

# A cell no run touched (the phone went away first, or no run reported its KPI) has no file and would be missing from the
# summary: mark it pending with the reason.
for arm in ${run_arms[@]+"${run_arms[@]}"}; do
  for k in $(kpis_of_arm "$arm"); do
    [[ -f "$results/$campaign/$lane/$arm/$k.jsonl" ]] || mark "$arm" "$k" pending "${away:-no run reported $k}"
  done
done

if [[ -n "$away" ]]; then
  lane_file pending "$away"
  echo "measure: lane phone pending: $away"
else
  lane_file ok ""
  echo "measure: lane phone done: ${#arms[@]} arms, $rounds rounds"
fi
