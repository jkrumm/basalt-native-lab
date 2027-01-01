# The Native Shell arm (arms/nsh): one TSX app for the Mac and the iPhone, its hello twins and the Rust module lab-nsh. No
# `make check` tier runs nsh-check: arm-nsh.yml does, on a push. An app is every directory of arms/nsh with an nsh.json.
NSH_APPS := $(patsubst %/nsh.json,%,$(wildcard arms/nsh/*/nsh.json))
NSH_EXT := arms/nsh/ext/lab-nsh/Cargo.toml
.PHONY: nsh-check nsh-test nsh-package nsh-crate nsh-app nsh-testability nsh-theme nsh-sim nsh-parse

# No Apple tool and no slot of its own: it runs in the Linux step image (docker/step-nsh) as on a Mac.
nsh-check: nsh-parse nsh-crate nsh-app nsh-testability ## The nsh arm: the module's lints and tests, types and headless UI tests of the app and its twin

nsh-test: ## nsh-check in an ordinary slot of the dev host
	@scripts/apple-slot --build $(MAKE) --no-print-directory nsh-check

nsh-crate: ## lab-nsh with the core and, as the twin builds it, without
	. scripts/lab-env.sh; . scripts/nsh-env.sh; set -e; \
	  export CARGO_TARGET_DIR="$${CARGO_TARGET_DIR:-$(CURDIR)/arms/nsh/target}"; \
	  cargo fmt --manifest-path $(NSH_EXT) --check; \
	  for f in "" "--features core"; do cargo clippy --config arms/nsh/.cargo/config.toml --locked --manifest-path $(NSH_EXT) --all-targets $$f -- -D warnings; \
	    cargo test --config arms/nsh/.cargo/config.toml --locked --manifest-path $(NSH_EXT) $$f; done

nsh-app: ## Types and headless UI tests of the app and its twin (LAB_DATASET_DIR: the manifest of this checkout, no photos needed)
	@test -n "$(NSH_APPS)" || { echo "nsh-check: no app under arms/nsh" >&2; exit 1; }
	@export LAB_DATASET_DIR="$(CURDIR)/dataset/images"; for app in $(NSH_APPS); do echo "== $$app"; \
	  (cd "$$app" && ../../../scripts/nsh.sh check && ../../../scripts/nsh.sh test) || exit 1; done

nsh-testability: ## Every testability command of both shells once, as arm-check runs them
	@set -e; h=arms/nsh/testability/headless.sh; for s in mac phone; do for v in prepare tree a11y input; do \
	  $$h $$s $$v >/dev/null; echo "$$s $$v ok"; done; done

nsh-theme: ## Write arms/nsh/app/theme.json from tokens/out (a test of nsh-app fails when it is stale)
	bun -e 'import { theme } from "./arms/nsh/app/tokens.ts"; await Bun.write("arms/nsh/app/theme.json", JSON.stringify(theme(false), null, 2) + "\n")'

NSH_TWINS ?= 1
nsh-package: ## The app and its hello twins (NSH_TWINS= leaves them out) for the Mac (ad-hoc signed) and the iOS simulator
	set -e; for a in nsh-mac $(if $(NSH_TWINS),nsh-mac-hello); do scripts/nsh-build.sh release $$a; done; \
	  for a in nsh-ios $(if $(NSH_TWINS),nsh-ios-hello); do scripts/nsh-build.sh sim $$a; done

nsh-sim: ## The iPhone app for the simulator (sim-shot.sh)
	scripts/nsh-build.sh sim nsh-ios

# In toolchain-check (check-fast and CI): the scripts parse, nothing of nsh is downloaded.
toolchain-check: nsh-parse
nsh-parse:
	@for f in scripts/nsh.sh scripts/nsh-env.sh scripts/nsh-build.sh arms/nsh/testability/headless.sh; do bash -n "$$f" || exit 1; done
	@if command -v shellcheck >/dev/null 2>&1; then shellcheck -S warning -x scripts/nsh.sh scripts/nsh-env.sh scripts/nsh-build.sh arms/nsh/testability/headless.sh || exit 1; fi

# The Mac side of the arm, as arm-nsh.yml's Mac job builds it (a part of `make apple`).
.PHONY: gate-nsh
gate-nsh:
	@scripts/changed.sh nsh -- scripts/apple-slot --build $(MAKE) --no-print-directory nsh-crate nsh-package
