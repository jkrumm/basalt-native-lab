# Basalt Native Lab. Targets grow with the rows that add them; see docs/PROTOCOL.md.
.DEFAULT_GOAL := doctor
.PHONY: doctor check-fast check

-include mk/*.mk

doctor: ## Toolchain check for the dev host: runs scripts/doctor.d/*.sh, last line "doctor: ok"
	@scripts/lab-doctor.sh

check-fast: core-fmt harness-fmt expo-check ## Lead tier
	@test -f docs/PROTOCOL.md && test -f docs/SPEC.md && echo "check-fast: ok"

# Make runs this recipe rule's prerequisites first, then those of mk/*.mk (lints, script tests, the web check), then these
# cargo builds. A red run stops before the builds it does not need. A gate-* target compiles only what the branch touches.
check-fast: toolchain-check gate-hello gate-core gate-harness

# Every part, whatever the branch touches: the target-specific export reaches all prerequisites.
check: export LAB_ALL := 1
check: check-fast ## Full gate
	@echo "check: ok"
