# The shared Rust core (nl-core-model). Toolchain: rust-toolchain.toml. Run under `factory slot run` on the dev host.
.PHONY: core-fmt core-clippy core-test

core-fmt: ## rustfmt check of the core workspace
	. scripts/lab-env.sh; cd core && cargo fmt --all --check

core-clippy: ## clippy of the core workspace, warnings are errors
	@scripts/target-seed.sh clone core
	. scripts/lab-env.sh; cd core && cargo clippy --workspace --all-targets --locked -- -D warnings
	. scripts/lab-env.sh; cd core && cargo clippy -p lab-core --no-default-features --locked -- -D warnings

core-test: ## Tests of the core workspace
	@scripts/target-seed.sh clone core
	. scripts/lab-env.sh; cd core && cargo nextest run --workspace --locked
