# Tokens (nl-tok-builders): basalt-ui's DTCG export in tokens/dtcg becomes Swift, Uniwind and Rust outputs in tokens/out.
# `make tokens` re-exports from the pinned basalt-ui (tokens/package.json, needs the network) and rebuilds the outputs;
# `make tokens-check` rebuilds from the committed export into a temp dir and fails on any difference.
# The lead tier runs the drift gate and the builders' tests; neither needs the network or an install. With expo-static
# (mk/expo.mk) they are the step `statics`.
.PHONY: statics gate-statics
statics: expo-static tokens-check tokens-test ## Static checks that need no install: the Expo arm's scripts and pins, the tokens

gate-statics:
	@scripts/changed.sh statics -- scripts/step.sh statics statics
check-fast: gate-statics

.PHONY: tokens tokens-export tokens-build tokens-check tokens-export-check tokens-test

tokens: tokens-export tokens-build ## Re-export the DTCG files from the pinned basalt-ui and rebuild tokens/out
tokens-export:
	cd tokens && bun install --frozen-lockfile && bun run export
tokens-build:
	bun tokens/build.ts

tokens-check: ## Drift gate: rebuild tokens/out from tokens/dtcg in a temp dir and diff; exit 1 naming the file that differs
	@tmp=$$(mktemp -d) && trap 'rm -rf "$$tmp"' EXIT && bun tokens/build.ts --out "$$tmp" >/dev/null && diff -rq "$$tmp" tokens/out && echo "tokens-check: ok"

tokens-export-check: ## Re-export from the pinned basalt-ui into a temp dir and diff against tokens/dtcg (network)
	@tmp=$$(mktemp -d) && trap 'rm -rf "$$tmp"' EXIT && cd tokens && bun install --frozen-lockfile >/dev/null && ./node_modules/.bin/basalt-ui tokens:css --format dtcg --out "$$tmp" >/dev/null && diff -rq "$$tmp" dtcg && echo "tokens-export-check: ok"

tokens-test: ## bun test of the builders
	bun test --cwd tokens
