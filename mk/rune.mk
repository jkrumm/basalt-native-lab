# The Rune arm: hello on the Mac and the iPhone, headless runs. Included by the root Makefile.
# Apple builds run in the Apple slot: scripts/apple-slot when it exists, else the factory slot of this repo.
RUNE_DIR := arms/rune
RUNE_OUT := $(RUNE_DIR)/target/release/hello
APPLE ?= $(if $(wildcard scripts/apple-slot),scripts/apple-slot,factory slot run --name basalt-native-lab-apple --)
CARGO ?= PATH="$$HOME/.cargo/bin:$$PATH" cargo
RUNE_JOBS ?= 4

.PHONY: rune-hello-mac rune-hello-ios rune-headless rune-test

rune-hello-mac: ## Release build of the Mac hello (tooling on: --snap, --tree, --script)
	cd $(RUNE_DIR) && $(APPLE) taskpolicy -b $(CARGO) build --locked --release -p hello --features tooling -j $(RUNE_JOBS)

rune-hello-ios: ## Build, sign with a development profile, install on the paired iPhone, print the rune.hello count
	$(APPLE) scripts/rune-ios.sh install

rune-headless: rune-hello-mac ## The four theme combinations as --tree and --snap files in arms/rune/target/headless
	@mkdir -p $(RUNE_DIR)/target/headless
	@for s in light dark light-contrast dark-contrast; do \
	  $(RUNE_OUT) --scene $$s --tree $(RUNE_DIR)/target/headless/$$s.tree.json --settle >/dev/null && \
	  $(RUNE_OUT) --scene $$s --snap $(RUNE_DIR)/target/headless/$$s.png --settle >/dev/null || exit 1; \
	done
	@ls $(RUNE_DIR)/target/headless

rune-test: ## Unit tests of the hello crate
	cd $(RUNE_DIR) && $(APPLE) taskpolicy -b $(CARGO) test --locked -p hello -j $(RUNE_JOBS)
