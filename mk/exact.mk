# The Expo Exact spike (arms/exact/hello, docs/spikes/exact.md): the pinned CLI (scripts/exact.sh) and the hello's builds.
# No `make check` tier builds it: the CLI and a first build take the better part of an hour from nothing.
EXACT_APP := arms/exact/hello
.PHONY: exact-mac exact-ios exact-test exact-parse exact-tokens

exact-mac: ## The Exact hello for the Mac, unsigned: $(EXACT_APP)/.exact/build/macos
	cd $(EXACT_APP) && ../../../scripts/apple-slot --build ../../../scripts/exact.sh build macos --unsigned

# `exact build ios --sdk simulator` refuses a source checkout (it wants a host pack); the development build is what links.
exact-ios: ## The Exact hello built for the iPhone simulator, installing nothing: $(EXACT_APP)/.exact/dev-ios
	cd $(EXACT_APP) && ../../../scripts/apple-slot --sim ../../../scripts/exact.sh dev ios --once --sim "iPhone 17" --no-interactive

exact-test: ## The Exact hello's headless test: the engine runs, the module is answered by the test
	cd $(EXACT_APP) && ../../../scripts/exact.sh test app.test.contract

# In toolchain-check (check-fast and CI): the scripts parse and the hello's colours are the token set's, nothing of Exact
# is downloaded.
toolchain-check: exact-parse exact-tokens
exact-parse:
	@for f in scripts/exact.sh scripts/doctor.d/exact.sh; do bash -n "$$f" || exit 1; done
	@if command -v shellcheck >/dev/null 2>&1; then shellcheck -S warning -x scripts/exact.sh scripts/doctor.d/exact.sh || exit 1; fi

exact-tokens:
	@want="$$(jq -cS '.sets[] | select(.id == "light") | .roles | {canvas: ."surface.canvas", card: ."surface.card", ink: ."ink.ink", brand: ."brand.brand-fill"}' tokens/out/themes.json)" && \
	  have="$$(jq -cS . $(EXACT_APP)/tokens.json)" && \
	  { [ "$$want" = "$$have" ] || { echo "exact: $(EXACT_APP)/tokens.json is $$have, the light token set says $$want" >&2; exit 1; }; }
