# The Native Shell spike (docs/spikes/nsh.md): a hello, no arm. Nothing here is part of `make check`.
.PHONY: nsh-test nsh-mac nsh-ios nsh-device

nsh-test: ## The bridge's Rust tests and the hello's headless UI tests
	. scripts/lab-env.sh; scripts/apple-slot --build cargo test --locked --manifest-path arms/nsh/ext/lab-nsh/Cargo.toml
	cd arms/nsh/hello && ../../../scripts/apple-slot --build ../../../scripts/nsh.sh test

nsh-mac: ## The nsh hello for the Mac, Developer ID signed
	scripts/nsh-build.sh mac

nsh-ios: ## The nsh hello for the iPhone, development signed
	scripts/nsh-build.sh ios

nsh-device: ## The same, installed on the paired iPhone
	scripts/nsh-build.sh device

# The lead gate lists its scripts by hand (mk/toolchain.mk): parse ours with it.
toolchain-check: nsh-parse
.PHONY: nsh-parse
nsh-parse:
	@for f in scripts/nsh.sh scripts/nsh-build.sh; do bash -n "$$f" || exit 1; done
	@if command -v shellcheck >/dev/null 2>&1; then shellcheck -S warning -x scripts/nsh.sh scripts/nsh-build.sh || exit 1; fi
