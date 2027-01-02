# The NitroUI arm (arms/nitro). nitro-static needs nothing installed (check-fast); nitro-app-check builds the core's
# XCFramework and the native projects' settings, so it runs on a hosted Mac (make hosted, arm-nitro.yml).
NITRO_ARM := arms/nitro
NITRO_APP := $(NITRO_ARM)/app

.PHONY: nitro-check nitro-static nitro-app-check nitro-app-suite gate-nitro nitro-build nitro-device

nitro-check: nitro-static nitro-app-check ## The NitroUI arm: script and pin checks, TypeScript, tests

nitro-static:
	@for f in $(NITRO_ARM)/build.sh $(NITRO_ARM)/testability/*.sh; do bash -n "$$f" || exit 1; done
	@if command -v shellcheck >/dev/null 2>&1; then shellcheck -S warning $(NITRO_ARM)/build.sh $(NITRO_ARM)/testability/*.sh || exit 1; fi
	@! jq -r '.dependencies + .devDependencies | to_entries[] | select(.value != "workspace:*") | .value' $(NITRO_APP)/package.json | grep -Ev '^[0-9]+\.[0-9]+\.[0-9]+$$' || { echo "nitro-static: a dependency is not pinned exactly" >&2; exit 1; }
check-fast: nitro-static

nitro-app-check:
	$(NITRO_ARM)/build.sh prepare
	@scripts/step.sh nitro-app nitro-app-suite

nitro-app-suite:
	cd $(NITRO_APP) && ./node_modules/.bin/tsc --noEmit
	cd $(NITRO_APP) && bun test tests

gate-nitro:
	@scripts/changed.sh nitro -- $(MAKE) --no-print-directory nitro-app-check

nitro-testability: ## Every testability command of the NitroUI arm once (testability/headless.sh), as arm-check runs them
	set -e; h=$(NITRO_ARM)/testability/headless.sh; $$h prepare; for v in tree a11y input; do $$h $$v >/dev/null; echo "$$v ok"; done
.PHONY: nitro-testability

gate-nitro-testability:
	@scripts/changed.sh nitro -- $(MAKE) --no-print-directory nitro-testability
.PHONY: gate-nitro-testability

nitro-build: ## Release build of the NitroUI app for the simulator (compile only: no Apple slot)
	scripts/apple-slot --build $(NITRO_ARM)/build.sh sim

nitro-device: ## Development-signed iPhone build of the NitroUI app (delivery's make arm-device)
	scripts/apple-slot $(NITRO_ARM)/build.sh device
