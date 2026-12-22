# The hosted workflows' own scripts (.github/workflows).
.PHONY: ci-rerun-test

check-fast: ci-rerun-test
ci-rerun-test: ## Hermetic test of the one re-run of a job that never got a runner
	@bash -n scripts/rerun-unacquired.sh
	@if command -v shellcheck >/dev/null 2>&1; then shellcheck -S warning scripts/rerun-unacquired.sh scripts/rerun-unacquired.test.sh || exit 1; fi
	@scripts/rerun-unacquired.test.sh
