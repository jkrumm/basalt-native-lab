# Session probe: what the dev host's GUI session can run (docs/spikes/session.md).
.PHONY: session-build session-check session-run session-lint

# Syntax of the session scripts, part of the lead tier (the probe itself builds under the Apple slot)
check-fast: session-lint
session-lint:
	@for s in scripts/session-*.sh scripts/xctrace-scratch.sh scripts/doctor.d/session.sh; do bash -n "$$s" || exit 1; done
	@python3 -I -c "import ast,sys; ast.parse(open('scripts/session-hitches.py').read())"
	@scripts/session-run.test.sh
	@echo "session-lint: ok"

session-build: ## Build, sign and install the session probe (under the Apple slot)
	scripts/session-build.sh

session-check: ## Gate: window visible at 110+ Hz, 100/100 input events, capture, hitches. Exit 0 only when all pass
	scripts/session-check.sh $(or $(MODE),bundle)

session-run: ## One spike run: make session-run MODE=bundle|bare SECS=1800 OUT=<dir>
	scripts/session-run.sh $(or $(MODE),bundle) $(or $(SECS),1800) $(or $(OUT),.session-runs/$(or $(MODE),bundle))
