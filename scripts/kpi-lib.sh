# shellcheck shell=bash
# Sourced by scripts/kpi-*.sh and arm-check.sh: the results files are the sampler's (harness/sampler/AGENTS.md).
# The caller sets root; LAB_RESULTS overrides results/ and SAMPLER the sampler binary (tests).
# shellcheck disable=SC2154

kpi_sampler() {
  if [[ -n "${SAMPLER:-}" ]]; then "$SAMPLER" "$@"; else cargo run --quiet --locked --manifest-path "$root/harness/sampler/Cargo.toml" -- "$@"; fi
}

# kpi_record <campaign> <arm> <kpi> <unit> <value> <samples json>: one run of the agent lane, with its own env file.
kpi_record() {
  local results="${LAB_RESULTS:-$root/results}" env="agent-$2-$3"
  kpi_sampler env --repo "$root" --out "$results/$1/env/$env.json"
  kpi_sampler record --campaign "$1" --lane agent --arm "$2" --kpi "$3" --unit "$4" --value "$5" --samples "$6" --env "$env" --results "$results"
}

# kpi_mark <campaign> <arm> <kpi> <reason>: the cell is "not run". An empty campaign records nothing.
kpi_mark() {
  [[ -n "$1" ]] || return 0
  local results="${LAB_RESULTS:-$root/results}" env="agent-$2-$3"
  kpi_sampler env --repo "$root" --out "$results/$1/env/$env.json"
  kpi_sampler record --campaign "$1" --lane agent --arm "$2" --kpi "$3" --env "$env" --status "not run" --reason "$4" --results "$results"
}
