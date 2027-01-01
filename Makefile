# Basalt Native Lab. Targets grow with the rows that add them; see docs/PROTOCOL.md.
.DEFAULT_GOAL := doctor
.PHONY: doctor check-fast check check-branch

-include mk/*.mk

doctor: ## Toolchain check for the dev host: runs scripts/doctor.d/*.sh, last line "doctor: ok"
	@scripts/lab-doctor.sh

check-fast: core-fmt harness-fmt ## Lead tier
	@test -f docs/PROTOCOL.md && test -f docs/SPEC.md && echo "check-fast: ok"

# The checks take their own test slots (project.yaml checks.ownSlots; the test-slot hook reads "slot run" here): every
# heavy part goes through `factory slot run` by itself (scripts/step.sh; Apple ones through scripts/apple-slot), so each is queued and placed on its own, and a
# new one does too. An outer slot would keep the parts a step host may take on the dev host.

# Make runs this recipe rule's prerequisites first, then those of mk/*.mk (lints, script tests, the web check), then these
# cargo builds. A red run stops before the builds it does not need. A gate-* target compiles only what the branch touches.
check-fast: toolchain-check gate-hello gate-core gate-harness gate-seed gate-exact-module

# Every local part, whatever the branch touches: the target-specific export reaches all prerequisites. The hosted Apple suites
# (mk/hosted.mk) follow the branch's change.
check: export LAB_ALL := 1
check: check-fast ## Full gate: every local part, and the hosted suites the branch touches
	@echo "check: ok"

# The gate of a landing (project.yaml checks.full): the full gate's parts, each only where the branch touches a file it reads
# and its content has not been green before. One Apple job runs at a time on the host, and a landing holds the merge window.
check-branch: check-fast ## Full gate of what the branch touches
	@echo "check-branch: ok"
