# Basalt Native Lab. Targets grow with the rows that add them; see docs/PROTOCOL.md.
.DEFAULT_GOAL := doctor
.PHONY: doctor check-fast check

-include mk/*.mk

doctor: ## Toolchain check for the dev host: runs scripts/doctor.d/*.sh, last line "doctor: ok"
	@scripts/lab-doctor.sh

check-fast: ci-core toolchain-check expo-check ## Lead tier
	@test -f docs/PROTOCOL.md && test -f docs/SPEC.md && echo "check-fast: ok"

check: check-fast core-test ## Full gate
	@echo "check: ok"
