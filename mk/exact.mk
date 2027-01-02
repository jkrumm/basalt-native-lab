# The Expo Exact arm (arms/exact): one Contract app for the Mac and the iPhone and its hello twin, built by the pinned CLI
# (scripts/exact.sh) through scripts/exact-build.sh. No check tier builds an app: a first build takes the better part of an hour.
EXACT_SCRIPTS := scripts/exact.sh scripts/exact-build.sh scripts/doctor.d/exact.sh arms/exact/testability/headless.sh
.PHONY: exact-check exact-swift-check exact-sim exact-design exact-design-drift gate-exact

exact-check: exact-design-drift ## The exact arm: `exact check` of the app and its twin for both targets, and the headless tests
	@set -e; for arm in exact-mac exact-mac-hello; do scripts/exact-build.sh check $$arm; done; \
	  cd arms/exact/app && ../../../scripts/exact.sh test app.test.contract --target macos --target ios

# Exact's Swift module test compiles the providers of the app it is run in, without the engine: about a minute, in an ordinary
# slot. `exact check` compiles no Swift, and only a build of the twin would else read its stub.
exact-swift-check: ## The hello twin's Swift (the stub and the port) against the types Exact generates; needs Xcode
	@if [ "$$(uname)" = Darwin ]; then scripts/exact-build.sh swift exact-mac-hello; else echo "exact-swift-check: skipped, needs a Mac"; fi

exact-sim: ## The iPhone app for the simulator (sim-shot.sh)
	scripts/exact-build.sh sim exact-ios

# What arm-exact.yml builds on a hosted Mac; EXACT_TWINS=1 adds the hello twins.
EXACT_TWINS ?=
.PHONY: exact-package
exact-package: ## The exact arm's Mac app (ad-hoc signed) and simulator app
	scripts/exact-build.sh release exact-mac
	scripts/exact-build.sh sim exact-ios
	@if [ -n "$(EXACT_TWINS)" ]; then set -ex; scripts/exact-build.sh release exact-mac-hello; scripts/exact-build.sh sim exact-ios-hello; fi

exact-design: ## Write arms/exact/app/app.forma, the app's colours, from tokens/out
	jq -r -f arms/exact/design.jq tokens/out/themes.json >arms/exact/app/app.forma

check check-branch: gate-exact
gate-exact:
	@scripts/changed.sh exact -- $(MAKE) --no-print-directory exact-check exact-swift-check

# The spike's hello (arms/exact/hello, docs/spikes/exact.md).
EXACT_APP := arms/exact/hello
.PHONY: exact-mac exact-ios exact-test exact-parse exact-tokens

exact-mac: ## The Exact hello for the Mac, unsigned: $(EXACT_APP)/.exact/build/macos
	cd $(EXACT_APP) && ../../../scripts/apple-slot --build ../../../scripts/exact.sh build macos --unsigned

# `exact build ios --sdk simulator` refuses a source checkout (it wants a host pack); the development build is what links.
exact-ios: ## The Exact hello built for the iPhone simulator, installing nothing: $(EXACT_APP)/.exact/dev-ios
	cd $(EXACT_APP) && ../../../scripts/apple-slot --sim ../../../scripts/exact.sh dev ios --once --sim "iPhone 17" --no-interactive

exact-test: ## The Exact hello's headless test: the engine runs, the module is answered by the test
	cd $(EXACT_APP) && ../../../scripts/exact.sh test app.test.contract

# The arm's one module (arms/exact/modules/lab, read its AGENTS.md): the logic crate's lints and tests, no Exact needed. It
# builds into core/target, where the core's dependencies already are; no seed holds its own crates, so none is stale.
EXACT_LAB := arms/exact/modules/lab
EXACT_LAB_CARGO := . scripts/lab-env.sh; CARGO_TARGET_DIR="$(CURDIR)/core/target" cargo
.PHONY: exact-module-test exact-module-check gate-exact-module
exact-module-test: ## The Exact module's Rust tests, on a temporary database
	@scripts/target-seed.sh clone core
	$(EXACT_LAB_CARGO) test --locked --manifest-path $(EXACT_LAB)/core/Cargo.toml

exact-module-check: ## rustfmt, clippy (warnings are errors) and the tests of the Exact module
	. scripts/lab-env.sh; cargo fmt --manifest-path $(EXACT_LAB)/core/Cargo.toml --check
	. scripts/lab-env.sh; rustfmt --edition 2024 --check $(EXACT_LAB)/rust/lib.rs dataset/corpus.rs tokens/covers.rs
	@scripts/target-seed.sh clone core
	$(EXACT_LAB_CARGO) clippy --all-targets --locked --manifest-path $(EXACT_LAB)/core/Cargo.toml -- -D warnings
	@$(MAKE) --no-print-directory exact-module-test

gate-exact-module:
	@scripts/changed.sh exact-module -- scripts/step.sh exact-module exact-module-check

# In toolchain-check (check-fast and CI): the scripts parse and both apps' colours are the token sets', nothing of Exact
# is downloaded.
toolchain-check: exact-parse exact-tokens exact-design-drift
exact-parse:
	@for f in $(EXACT_SCRIPTS); do bash -n "$$f" || exit 1; done
	@if command -v shellcheck >/dev/null 2>&1; then shellcheck -S warning -x $(EXACT_SCRIPTS) || exit 1; fi

exact-design-drift:
	@jq -r -f arms/exact/design.jq tokens/out/themes.json | diff - arms/exact/app/app.forma || { echo "exact: app.forma is not what the tokens say: make exact-design" >&2; exit 1; }
	@for accent in $$(sed -n 's/^  accent = //p' arms/exact/app/app.forma | tr -d '|'); do grep -q "\"$$accent\"" arms/exact/app/app.contract || { echo "exact: app.contract's after() does not know the accent $$accent" >&2; exit 1; }; done

exact-tokens:
	@want="$$(jq -cS '.sets[] | select(.id == "light") | .roles | {canvas: ."surface.canvas", card: ."surface.card", ink: ."ink.ink", brand: ."brand.brand-fill"}' tokens/out/themes.json)" && \
	  have="$$(jq -cS . $(EXACT_APP)/tokens.json)" && \
	  { [ "$$want" = "$$have" ] || { echo "exact: $(EXACT_APP)/tokens.json is $$have, the light token set says $$want" >&2; exit 1; }; }
