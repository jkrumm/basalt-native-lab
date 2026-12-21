# The harness (nl-harness-sampler): the sampler and the results pipeline in harness/sampler, its own Cargo workspace.
# Run under `factory slot run` on the dev host.
SAMPLER_DIR := harness/sampler
# Fixture campaigns of the sampler's tests answer to the same target when results/ has no such campaign.
RESULTS ?= $(if $(wildcard results/$(CAMPAIGN)),results,$(SAMPLER_DIR)/tests/fixtures)

.PHONY: harness-fmt harness-clippy harness-test harness-check report-data ios-selftest ios-lint measure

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

# The iPhone runner (nl-harness-ios): one XCUITest bundle drives any iPhone arm by bundle id (harness/ios-runner/AGENTS.md).
IOS_RUNNER := harness/ios-runner

ios-selftest: ## 10 swipes against the system Settings app by bundle id, then the Animation Hitches table (needs the phone; Apple slot)
	scripts/apple-slot $(IOS_RUNNER)/Scripts/run.sh selftest

measure: ## Measure one lane: make measure LANE=phone ARMS=<ids|all|none> CAMPAIGN=<tag> [ROUNDS=n]; a phone away marks every cell "pending", exit 0
	@test -n "$(CAMPAIGN)" || { echo "measure: CAMPAIGN=<tag> is required" >&2; exit 2; }
	@case "$(LANE)" in \
	  phone) scripts/apple-slot $(IOS_RUNNER)/Scripts/measure.sh --campaign "$(CAMPAIGN)" --arms "$(or $(ARMS),all)" $(if $(ROUNDS),--rounds $(ROUNDS)) ;; \
	  *) echo "measure: LANE=$(LANE) has no driver; the phone lane is LANE=phone" >&2; exit 2 ;; \
	esac

# Part of the lead tier: the runner's scripts parse and the hermetic tests of the parts that need no phone pass.
check-fast: ios-lint
ios-lint:
	@for f in scripts/ios-device.sh $(IOS_RUNNER)/Scripts/*.sh; do bash -n "$$f" || exit 1; done
	@if command -v shellcheck >/dev/null 2>&1; then shellcheck -S warning scripts/ios-device.sh $(IOS_RUNNER)/Scripts/*.sh || exit 1; fi
	@python3 -I -c "import ast,sys; ast.parse(open('$(IOS_RUNNER)/Scripts/hitches.py').read())"
	@$(IOS_RUNNER)/Scripts/runner.test.sh
