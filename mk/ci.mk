# The portable core checks (nl-ci-base). The Linux job of check.yml and the factory's remote `core` step both run `make ci-core`.
# Apple code stays on the dev host and in each arm's own workflow.
.PHONY: ci-core

ci-core: core-fmt core-clippy core-test ## Portable core checks: fmt, clippy with warnings as errors, nextest (Linux CI runs this too)

# The lead tier compiles a part only where the branch touches what it reads (scripts/changed.sh, which holds that list).
# core-fmt stays a plain prerequisite of check-fast.
.PHONY: gate-core changed-test

gate-core:
	@scripts/changed.sh core -- $(MAKE) --no-print-directory core-clippy core-test

check-fast: changed-test
changed-test: ## Hermetic test of the path gate: which change compiles what
	@bash -n scripts/changed.sh
	@if command -v shellcheck >/dev/null 2>&1; then shellcheck -S warning scripts/changed.sh scripts/changed.test.sh || exit 1; fi
	@scripts/changed.sh gate -- scripts/changed.test.sh
