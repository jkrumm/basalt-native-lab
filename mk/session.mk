# Session probe: what the dev host's GUI session can run (docs/spikes/session.md).
.PHONY: session-build session-check session-run

session-build: ## Build, sign and install the session probe (under the Apple slot)
	scripts/session-build.sh

session-check: ## Gate: window visible at 110+ Hz, 100/100 input events, capture, hitches. Exit 0 only when all pass
	scripts/session-check.sh $(or $(MODE),bundle)

session-run: ## One spike run: make session-run MODE=bundle|bare SECS=1800 OUT=<dir>
	scripts/session-run.sh $(or $(MODE),bundle) $(or $(SECS),1800) $(or $(OUT),.session-runs/$(or $(MODE),bundle))
