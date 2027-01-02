# Disk: idle build output of the main checkout and its worktrees (scripts/prune-build.sh; the outbox job runs it every 600 s).
.PHONY: prune-build prune-lint

prune-build: ## Remove build output idle for IDLE minutes (default 60) from the main checkout, the worktrees and the Exact checkouts, with no build running
	@scripts/prune-build.sh $(IDLE)

check-fast: prune-lint
prune-lint:
	@for f in scripts/prune-build.sh scripts/prune-build.test.sh scripts/outbox-job.sh; do bash -n "$$f" || exit 1; done
	@if command -v shellcheck >/dev/null 2>&1; then shellcheck -S warning scripts/prune-build.sh scripts/prune-build.test.sh scripts/outbox-job.sh || exit 1; fi
	@scripts/prune-build.test.sh
