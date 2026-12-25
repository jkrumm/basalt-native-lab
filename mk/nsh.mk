# Native Shell (docs/spikes/nsh.md). Nothing here is part of `make check`. An app is every directory of arms/nsh with an nsh.json.
NSH_APPS := $(patsubst %/nsh.json,%,$(wildcard arms/nsh/*/nsh.json))

.PHONY: nsh-check nsh-test nsh-package nsh-mac nsh-ios nsh-device

# No Apple tool: it runs in the Linux step image (docker/step-nsh) as on a Mac.
nsh-check: ## The bridge's Rust tests, then type check and headless UI tests of every nsh app
	. scripts/lab-env.sh; cargo test --locked --manifest-path arms/nsh/ext/lab-nsh/Cargo.toml
	@test -n "$(NSH_APPS)" || { echo "nsh-check: no app under arms/nsh" >&2; exit 1; }
	@for app in $(NSH_APPS); do echo "== $$app"; (cd "$$app" && ../../../scripts/nsh.sh check && ../../../scripts/nsh.sh test) || exit 1; done

nsh-test: ## nsh-check in an ordinary slot of the dev host
	@scripts/apple-slot --build $(MAKE) --no-print-directory nsh-check

# Unsigned for the Mac, ad hoc for the simulator; signed builds are nsh-mac and nsh-ios on the dev host.
nsh-package: ## Every nsh app packaged for the Mac and the iOS simulator, without a signing identity
	@test -n "$(NSH_APPS)" || { echo "nsh-package: no app under arms/nsh" >&2; exit 1; }
	@for app in $(NSH_APPS); do for target in macos ios-simulator; do echo "== $$app $$target"; (cd "$$app" && ../../../scripts/apple-slot --build ../../../scripts/nsh.sh package --target "$$target" -o ".nsh/out/unsigned-$$target") || exit 1; done; done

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
