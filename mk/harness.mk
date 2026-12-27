# The harness: the sampler and the results pipeline in harness/sampler (its own Cargo workspace; run it under
# `factory slot run` on the dev host) and the Mac driver in harness/labdrive (Swift; runs in the Apple slot).
SAMPLER_DIR := harness/sampler
# Fixture campaigns of the sampler's tests answer to the same target when results/ has no such campaign.
RESULTS ?= $(if $(wildcard results/$(CAMPAIGN)),results,$(SAMPLER_DIR)/tests/fixtures)

.PHONY: harness-fmt harness-clippy harness-test harness-check report-data ios-selftest ios-lint labdrive labdrive-lint labdrive-test labdrive-selftest measure

harness-check: harness-fmt harness-clippy harness-test ## Sampler: fmt, clippy with warnings as errors, nextest

.PHONY: harness-suite
harness-suite: harness-clippy harness-test

# macOS only (mach clock, proc_pid_rusage), so check.yml cannot judge it: the dev host's run is the only one.
.PHONY: gate-harness
gate-harness:
	@scripts/changed.sh harness -- scripts/step.sh harness harness-suite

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

measure: ## Measure one lane: make measure LANE=agent|owner|phone ARMS=<ids|all> CAMPAIGN=<tag> [ROUNDS=20] (Apple slot; the agent lane about 4 h). LANE=phone also takes ARMS=none; a phone away marks every cell "pending", exit 0
	@test -n "$(CAMPAIGN)" || { echo "measure: CAMPAIGN=<tag> is required" >&2; exit 2; }
	@case "$(LANE)" in \
	  phone) scripts/apple-slot --alone $(IOS_RUNNER)/Scripts/measure.sh --campaign "$(CAMPAIGN)" --arms "$(or $(ARMS),all)" $(if $(ROUNDS),--rounds $(ROUNDS)) ;; \
	  agent|owner) scripts/apple-slot --alone scripts/measure.sh "$(LANE)" "$(or $(ARMS),all)" "$(CAMPAIGN)" $(ROUNDS) ;; \
	  *) echo "measure: LANE=$(LANE) has no driver; LANE is agent, owner or phone" >&2; exit 2 ;; \
	esac

# Part of the lead tier: the runner's scripts parse and the hermetic tests of the parts that need no phone pass.
check-fast: ios-lint
ios-lint:
	@for f in scripts/ios-device.sh $(IOS_RUNNER)/Scripts/*.sh; do bash -n "$$f" || exit 1; done
	@if command -v shellcheck >/dev/null 2>&1; then shellcheck -S warning scripts/ios-device.sh $(IOS_RUNNER)/Scripts/*.sh || exit 1; fi
	@python3 -I -c "import ast,sys; ast.parse(open('$(IOS_RUNNER)/Scripts/hitches.py').read())"
	@scripts/changed.sh runner -- $(IOS_RUNNER)/Scripts/runner.test.sh

# The driver compiles in the Apple slot, whose queue can be long: the lead tier checks its scripts and the scenario files' syntax, the full gate runs its tests.
LABDRIVE = "$(or $(BASALT_LAB_HOME),$(HOME)/BasaltLab)/bin/labdrive"
check-fast: labdrive-lint
.PHONY: gate-labdrive
gate-labdrive:
	@scripts/changed.sh labdrive -- $(MAKE) --no-print-directory labdrive-test
check check-branch: gate-labdrive

labdrive-lint:
	@for s in scripts/labdrive-build.sh scripts/measure.sh scripts/doctor.d/labdrive.sh scripts/labdrive-stamp.sh scripts/labdrive-stamp.test.sh; do bash -n "$$s" || exit 1; done
	@sh -n scripts/labdrive-shim.sh
	@if command -v shellcheck >/dev/null 2>&1; then shellcheck -S warning scripts/labdrive-stamp.sh scripts/labdrive-stamp.test.sh scripts/labdrive-shim.sh || exit 1; fi
	@scripts/labdrive-stamp.test.sh
	@for s in scripts/console.sh scripts/console.test.sh; do bash -n "$$s" || exit 1; done
	@scripts/console.test.sh
	@for f in spec/scenarios/*.json; do python3 -I -m json.tool "$$f" >/dev/null || { echo "labdrive-lint: $$f" >&2; exit 1; }; done
	@echo "labdrive-lint: ok"

labdrive-test: ## Mac driver: swift test (an ordinary slot)
	scripts/apple-slot --build swift test --jobs $(TEST_JOBS) --package-path harness/labdrive

labdrive: ## Build, sign and install the Mac driver at BASALT_LAB_HOME/bin (Apple slot)
	scripts/apple-slot scripts/labdrive-build.sh

labdrive-selftest: ## The driver counts the stalls of its own window (LANE=agent|owner); exit 3 when the session check fails
	@scripts/labdrive-stamp.sh check
	LAB_DRIVER_CHECKED=1 scripts/apple-slot $(LABDRIVE) selftest --lane $(or $(LANE),agent)

# The owner lane kit (harness/owner): what runs and is rated on the MacBook, and how it comes back.
.PHONY: deploy-kit rating-set collect-owner owner-test

deploy-kit: ## Push the owner kit (lab-owner-run, pages, labdrive, sampler) and tool-lab (the dataset) to the MacBook ([CAMPAIGN=c]; Apple slot)
	@CAMPAIGN="$(CAMPAIGN)" scripts/owner-kit.sh

rating-set: ## Blind rating set from results/<c>/frames to the MacBook, the key stays here (CAMPAIGN=c [SEED=n] [NOPUSH=1])
	@scripts/rating-set.sh "$(CAMPAIGN)"

collect-owner: ## Fetch the owner lane's results and JSON files from the MacBook and pack them (CAMPAIGN=c [DRY=1])
	@scripts/collect-owner.sh "$(CAMPAIGN)"

check-fast: owner-test
owner-test: ## Hermetic tests of the owner kit: rating set, pages, runner with a stub driver
	@for f in harness/owner/lab-owner-run "harness/owner/Start owner run.command" scripts/rating-set.sh scripts/owner-kit.sh scripts/collect-owner.sh harness/owner/tool-lab; do bash -n "$$f" || exit 1; done
	@if command -v shellcheck >/dev/null 2>&1; then shellcheck -S warning harness/owner/lab-owner-run "harness/owner/Start owner run.command" scripts/rating-set.sh scripts/owner-kit.sh scripts/collect-owner.sh harness/owner/tool-lab || exit 1; fi
	bun test --timeout 60000 ./harness/owner/tests

# Testability, size, build time, LOC and the accessibility walk (nl-harness-a11y). CAMPAIGN=c records through the sampler.
.PHONY: a11y-fixture arm-check kpi-loc kpi-size kpi-build kpi-change kpi-test

a11y-fixture: ## The a11y walker's fixture app at harness/labdrive/Fixtures/A11yFixture.app (Apple slot)
	scripts/apple-slot --build scripts/a11y-fixture.sh

arm-check: ## Testability 0-5 of one arm (ARM=id [CAMPAIGN=c]); the scenarios need the GUI session and labdrive
	@test -n "$(ARM)" || { echo "arm-check: ARM=<arm id> is required" >&2; exit 2; }
	@scripts/arm-check.sh $(ARM) $(if $(CAMPAIGN),--campaign "$(CAMPAIGN)")

kpi-loc: ## Code lines of spec/loc.toml ([ARM=id] [CAMPAIGN=c])
	@scripts/kpi-loc.sh $(ARM) $(if $(CAMPAIGN),--campaign "$(CAMPAIGN)")

kpi-change: ## Change cost from results/change (ARM=id [CAMPAIGN=c])
	@test -n "$(ARM)" || { echo "kpi-change: ARM=<arm id> is required" >&2; exit 2; }
	@scripts/kpi-change.sh $(ARM) $(if $(CAMPAIGN),--campaign "$(CAMPAIGN)")

kpi-size: ## Release .app size on disk and zipped (ARM=id [CAMPAIGN=c])
	@test -n "$(ARM)" || { echo "kpi-size: ARM=<arm id> is required" >&2; exit 2; }
	@scripts/kpi-size.sh $(ARM) $(if $(CAMPAIGN),--campaign "$(CAMPAIGN)")

kpi-build: ## Clean and incremental build seconds, load under 1 (ARM=id [CAMPAIGN=c]; Apple slot)
	@test -n "$(ARM)" || { echo "kpi-build: ARM=<arm id> is required" >&2; exit 2; }
	@scripts/kpi-build.sh $(ARM) $(if $(CAMPAIGN),--campaign "$(CAMPAIGN)")

check-fast: kpi-test
kpi-test: ## Hermetic tests of arm-check and the kpi scripts
	@for f in scripts/arm-check.sh scripts/kpi-*.sh scripts/a11y-fixture.sh scripts/sim-shot.sh; do bash -n "$$f" || exit 1; done
	@if command -v shellcheck >/dev/null 2>&1; then shellcheck -S warning scripts/arm-check.sh scripts/kpi-*.sh scripts/a11y-fixture.sh scripts/sim-shot.sh scripts/change-record.sh scripts/change-record.test.sh || exit 1; fi
	@scripts/kpi.test.sh
	@scripts/change-record.test.sh
