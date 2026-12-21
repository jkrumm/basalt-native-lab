# The portable core checks (nl-ci-base). The Linux job of check.yml and the factory's remote `core` step both run `make ci-core`.
# Apple code stays on the dev host and in each arm's own workflow.
.PHONY: ci-core

ci-core: core-fmt core-clippy core-test ## Portable core checks: fmt, clippy with warnings as errors, nextest (Linux CI runs this too)
