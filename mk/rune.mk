# The Rune arm: hello on the Mac and the iPhone, headless runs. Apple steps run through scripts/apple-slot.
RUNE_DIR := arms/rune
RUNE_OUT := $(RUNE_DIR)/target/release/hello
RUNE_SLOT := scripts/apple-slot
RUNE_JOBS ?= 4
RUNE_CARGO := cd $(RUNE_DIR) && PATH="$$HOME/.cargo/bin:$$PATH" taskpolicy -b cargo

.PHONY: rune-hello-mac rune-hello-ios rune-headless rune-test rune-parse

# The lead gate (toolchain-check, mk/toolchain.mk) lists its scripts by hand: parse ours with it.
toolchain-check: rune-parse
rune-parse:
	@bash -n scripts/rune-ios.sh

rune-hello-mac: ## Release build of the Mac hello (tooling on: --snap, --tree, --script)
	$(RUNE_SLOT) --build bash -c '$(RUNE_CARGO) build --locked --release -p hello --features tooling -j $(RUNE_JOBS)'

rune-hello-ios: ## Build, sign with a development profile, install on the paired iPhone, print the rune.hello count
	$(RUNE_SLOT) scripts/rune-ios.sh install

rune-headless: ## The four theme combinations as --tree and --snap files in arms/rune/target/headless
	@mkdir -p $(RUNE_DIR)/target/headless
	@for s in light dark light-contrast dark-contrast; do \
	  $(RUNE_OUT) --scene $$s --tree $(RUNE_DIR)/target/headless/$$s.tree.json >/dev/null 2>&1 && \
	  $(RUNE_OUT) --scene $$s --snap $(RUNE_DIR)/target/headless/$$s.png >/dev/null 2>&1 || { echo "rune-headless: $$s failed (make rune-hello-mac first)"; exit 1; }; \
	done
	@ls $(RUNE_DIR)/target/headless

rune-test: ## Unit tests of the hello crate
	$(RUNE_SLOT) --build bash -c '$(RUNE_CARGO) test --locked -p hello -j $(RUNE_JOBS)'
