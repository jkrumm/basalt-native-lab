# Tauri arm (nl-spike-tauri, nl-tauri-shell). The two binaries share arms/tauri/web (React and basalt-ui) and arms/tauri/app
# (the lab-tauri crate); arms/tauri/cef and arms/tauri/wry each add one runtime. Apple builds run through scripts/apple-slot.
.PHONY: tauri-spike tauri-web-check tauri-testability tauri-test tauri-build tauri-parse

TAURI_WEB := arms/tauri/web
TAURI_APP := arms/tauri/app
TAURI_SLOT := factory slot run --name basalt-native-lab-tauri --

tauri-spike: ## Build, sign and probe both Tauri hello twins (slow: CEF compiles)
	scripts/apple-slot scripts/tauri-spike.sh

tauri-web-check: ## The frontend: bun check (basalt-ui lint, build, types), basalt-ui doctor, bun test
	cd $(TAURI_WEB) && bun install --frozen-lockfile && bun run check && ./node_modules/.bin/basalt-ui doctor && bun test --isolate src

tauri-testability: ## The arms' testability input on the built page: needs a local Chrome; fails when a Board target is off its card
	cd $(TAURI_WEB) && bun install --frozen-lockfile && bun run build
	bun arms/tauri/testability/headless.ts input

tauri-test: ## The lab-tauri crate: rustfmt, clippy with warnings as errors, nextest (under a factory slot where there is one)
	@scripts/target-seed.sh clone tauri
	cd $(TAURI_APP) && export PATH="$$HOME/.cargo/bin:$$PATH" CARGO_BUILD_JOBS=$(TEST_JOBS); \
	slot=""; if command -v factory >/dev/null 2>&1; then slot="$(TAURI_SLOT)"; fi; \
	cargo fmt --check && $$slot cargo clippy --all-targets --locked -- -D warnings && $$slot cargo nextest run -p lab-tauri --locked

tauri-build: ## Release .app of one binary: make tauri-build ARM=cef|wry (run as scripts/apple-slot --build make tauri-build ARM=cef)
	@test -n "$(ARM)" || { echo "tauri-build: ARM=cef|wry is required" >&2; exit 2; }
	scripts/tauri-build.sh $(ARM) $(PROFILE)

# The lead gate (toolchain-check, mk/toolchain.mk) lists its scripts by hand: parse ours with it.
toolchain-check: tauri-parse
tauri-parse:
	@for f in scripts/tauri-build.sh scripts/tauri-spike.sh scripts/tauri-ios.sh; do bash -n "$$f" || exit 1; done
	@if command -v shellcheck >/dev/null 2>&1; then shellcheck -S warning scripts/tauri-build.sh scripts/tauri-ios.sh || exit 1; fi

.PHONY: gate-web
gate-web:
	@scripts/changed.sh web -- scripts/step.sh web tauri-web-check

check-fast: gate-web
.PHONY: gate-tauri
gate-tauri:
	@scripts/changed.sh tauri -- $(MAKE) --no-print-directory tauri-test
check check-branch: gate-tauri
.PHONY: gate-tauri-testability
gate-tauri-testability:
	@scripts/changed.sh tauri-testability -- $(MAKE) --no-print-directory tauri-testability
check check-branch: gate-tauri-testability
