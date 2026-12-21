# The shared Rust core (nl-core-model). Toolchain: rust-toolchain.toml. Run under `factory slot run` on the dev host.
.PHONY: core-fmt core-clippy core-test

core-fmt: ## rustfmt check of the core workspace
	cd core && cargo fmt --all --check

core-clippy: ## clippy of the core workspace, warnings are errors
	cd core && cargo clippy --workspace --all-targets --locked -- -D warnings

core-test: ## Tests of the core workspace
	cd core && cargo nextest run --workspace --locked
