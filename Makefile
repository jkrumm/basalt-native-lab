# Basalt Native Lab. Targets grow with the rows that add them; see docs/PROTOCOL.md.
.PHONY: doctor check-fast check

doctor: ## Toolchain check for the dev host (grows with nl-spike-toolchain)
	@test -f docs/PROTOCOL.md && test -f docs/SPEC.md && echo "doctor: ok"

check-fast: ## Lead tier
	@test -f docs/PROTOCOL.md && test -f docs/SPEC.md && echo "check-fast: ok (no code yet)"

check: check-fast ## Full gate
	@echo "check: ok"
