# The harness (nl-harness-sampler): the sampler and the results pipeline in harness/sampler, its own Cargo workspace.
# Run under `factory slot run` on the dev host.
SAMPLER_DIR := harness/sampler
# Fixture campaigns of the sampler's tests answer to the same target when results/ has no such campaign.
RESULTS ?= $(if $(wildcard results/$(CAMPAIGN)),results,$(SAMPLER_DIR)/tests/fixtures)

.PHONY: harness-fmt harness-clippy harness-test harness-check report-data

check-fast: harness-check
harness-check: harness-fmt harness-clippy harness-test ## Sampler: fmt, clippy with warnings as errors, nextest

harness-fmt:
	. scripts/lab-env.sh; cd $(SAMPLER_DIR) && cargo fmt --check

harness-clippy:
	. scripts/lab-env.sh; cd $(SAMPLER_DIR) && cargo clippy --all-targets --locked -- -D warnings

harness-test:
	. scripts/lab-env.sh; cd $(SAMPLER_DIR) && cargo nextest run --locked

report-data: ## Write results/<campaign>/summary.json (CAMPAIGN=c); exit 1 when the campaign mixes core sha, dataset hash or Rune rev
	@test -n "$(CAMPAIGN)" || { echo "report-data: CAMPAIGN=<tag> is required" >&2; exit 2; }
	@. scripts/lab-env.sh; cargo run --quiet --locked --manifest-path $(SAMPLER_DIR)/Cargo.toml -- report-data --campaign "$(CAMPAIGN)" --results "$(RESULTS)"
