# Warm cargo targets for new worktrees (scripts/target-seed.sh). The compile targets are what a seed holds: what the
# gates compile, with their flags and environment. A gate that compiles something new adds it here.
.PHONY: target-seed target-seed-core target-seed-tauri target-seed-rune

target-seed: ## Build the missing cargo seeds of origin/master now, in the foreground
	@scripts/target-seed.sh build

# Each runs by cargo-target-seed with CARGO_TARGET_DIR set to the seed being made, which starts as a copy of the last one:
# emptied first, so a seed holds one build.
target-seed-core: export CARGO_INCREMENTAL := 0
target-seed-core:
	rm -rf "$${CARGO_TARGET_DIR:?}"/*
	cd core && . ffi/build-env.sh && for t in aarch64-apple-darwin aarch64-apple-ios aarch64-apple-ios-sim; do \
	  cargo build --locked --release -p lab-ffi --lib --target $$t || exit 1; done && \
	  cargo build --locked -p lab-ffi --features cli --bin uniffi-bindgen
# Last: the bridge's deployment target rebuilds the C dependencies, and the gates' clippy and tests run without it.
	. scripts/lab-env.sh; cd core && cargo clippy --workspace --all-targets --locked -- -D warnings && cargo clippy -p lab-core --no-default-features --locked -- -D warnings && cargo test --workspace --locked --no-run

target-seed-tauri: export CARGO_INCREMENTAL := 0
target-seed-tauri:
	rm -rf "$${CARGO_TARGET_DIR:?}"/*
	. scripts/lab-env.sh; cd arms/tauri/app && cargo clippy --all-targets --locked -- -D warnings && cargo test -p lab-tauri --locked --no-run

# What rune-check compiles, with the flags of scripts/rune-cargo.sh.
target-seed-rune: export CARGO_INCREMENTAL := 0
target-seed-rune:
	rm -rf "$${CARGO_TARGET_DIR:?}"/*
	. scripts/lab-env.sh; cd arms/rune && cargo clippy --all-targets --locked -- -D warnings && cargo test --locked --no-run

.PHONY: seed-lint gate-seed
check-fast: seed-lint
seed-lint:
	@for f in scripts/target-seed.sh scripts/target-seed.test.sh; do bash -n "$$f" || exit 1; done
	@if command -v shellcheck >/dev/null 2>&1; then shellcheck -x -S warning scripts/target-seed.sh scripts/target-seed.test.sh || exit 1; fi

# An edit older than the seed is still compiled; the include_ inputs lie under --own.
gate-seed:
	@scripts/changed.sh seed -- scripts/target-seed.test.sh
