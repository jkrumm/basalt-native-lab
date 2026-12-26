# The portable core checks (nl-ci-base). The Linux job of check.yml and the factory's remote `core` step both run `make ci-core`.
# Apple code stays on the dev host and in each arm's own workflow.
.PHONY: ci-core

ci-core: core-fmt core-clippy core-test ## Portable core checks: fmt, clippy with warnings as errors, nextest (Linux CI runs this too)

# The lead tier compiles a part only where the branch touches what it reads (scripts/changed.sh, which holds that list).
# core-fmt stays a plain prerequisite of check-fast.
.PHONY: gate-core changed-test

gate-core:
	@scripts/changed.sh core -- scripts/step.sh core ci-core

# The step runs on Linux, which builds imageio's portable backend and no Apple cfg: what only Apple compiles is linted and
# tested here, in the full gate.
.PHONY: core-apple gate-core-apple
core-apple: ## The Apple paths of the core: clippy and tests of imageio (ImageIO) and lab-ffi (signposts), macOS only
	@scripts/target-seed.sh clone core
	. scripts/lab-env.sh; cd core && cargo clippy -p imageio -p lab-ffi --all-targets --locked -- -D warnings
	. scripts/lab-env.sh; cd core && cargo nextest run -p imageio -p lab-ffi --locked

gate-core-apple:
	@scripts/changed.sh core-apple -- scripts/step.sh imageio core-apple
check check-branch: gate-core-apple

check-fast: changed-test
changed-test: ## Hermetic test of the path gate: which change compiles what
	@bash -n scripts/changed.sh
	@if command -v shellcheck >/dev/null 2>&1; then shellcheck -S warning scripts/changed.sh scripts/changed.test.sh || exit 1; fi
	@scripts/changed.sh gate -- scripts/changed.test.sh
