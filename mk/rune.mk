# The Rune arm: one app for the Mac and the iPhone and its floor twin. Compiles and ad hoc bundles run in apple-slot --build
# (an ordinary factory slot); only the iPhone device signing holds the Apple slot.
# Cold builds are long (docs/spikes/rune.md): a Mac release about 40 min, an iPhone one about 40 min.
RUNE_DIR := arms/rune
RUNE_CARGO := scripts/rune-cargo.sh
TARGET ?= sim
PKG ?= lab-rune

.PHONY: rune-fmt rune-check gate-rune rune-build rune-ios-build rune-hello-build rune-parse

check-fast: rune-fmt
gate-rune:
	@scripts/changed.sh rune -- $(MAKE) --no-print-directory rune-check
check check-branch: gate-rune

# The lead gate (toolchain-check, mk/toolchain.mk) lists its scripts by hand: parse ours with it.
toolchain-check: rune-parse
rune-parse:
	@for f in scripts/rune-cargo.sh scripts/rune-mac.sh scripts/rune-ios.sh; do bash -n "$$f" || exit 1; done
	@if command -v shellcheck >/dev/null 2>&1; then shellcheck -S warning -x scripts/rune-cargo.sh scripts/rune-mac.sh scripts/rune-ios.sh || exit 1; fi

rune-fmt: ## rustfmt over the Rune arm
	cd $(RUNE_DIR) && PATH="$$HOME/.cargo/bin:$$PATH" cargo fmt --all --check

rune-check: rune-fmt ## Clippy with warnings as errors and the tests of the Rune arm
	@scripts/target-seed.sh clone rune
	$(RUNE_CARGO) clippy --all-targets -- -D warnings
	$(RUNE_CARGO) nextest run

rune-build: ## Release build and ad-hoc signed bundle of the Mac app, in arms/rune/target/bundle
	scripts/rune-mac.sh lab-rune

rune-hello-build: ## The hello twin of the Mac app
	scripts/rune-mac.sh lab-rune-hello

rune-ios-build: ## The iPhone app for the simulator; TARGET=device signs for the paired iPhone, PKG=lab-rune-hello builds the twin
	scripts/rune-ios.sh $(TARGET) $(PKG)
