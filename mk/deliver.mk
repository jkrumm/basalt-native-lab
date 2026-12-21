# Delivery of the Mac arms (nl-deliver-mac): sign each changed arm with Developer ID and push it to the MacBook,
# notarize at a campaign tag, and read back what the MacBook holds. The MacBook side is its installer (docs/macbook.md of the
# dotfiles). ARMS=id,id limits any of these to those Mac arms (ids from arms/*/arm.toml).
.PHONY: deploy arm-release notarize verify version deliver-check

comma := ,

deploy: ## Build, Developer ID sign and push every Mac arm that differs from the MacBook's installed.json (ARMS=ids, FORCE=1)
	@scripts/mac-deploy.sh run $(subst $(comma), ,$(ARMS))

arm-release: ## Run one arm's release recipe in the Apple slot and stamp its version and LabSha (ARM=id)
	@test -n "$(ARM)" || { echo "arm-release: ARM=<arm id> is required" >&2; exit 2; }
	@scripts/mac-deploy.sh release $(ARM)

notarize: ## Notarize, staple and push the Mac arms of a campaign tag, results/<tag>/notarize.json (TAG=campaign-<n>, ARMS=ids)
	@test -n "$(TAG)" || { echo "notarize: TAG=campaign-<n> is required" >&2; exit 2; }
	@scripts/mac-notarize.sh $(TAG) $(subst $(comma), ,$(ARMS))

verify: ## Print each Mac arm as the MacBook holds it; fails when one is stale or the MacBook does not answer
	@scripts/lab-verify.sh $(subst $(comma), ,$(ARMS))

version: ## The LabSha of the newest install on the MacBook
	@scripts/lab-verify.sh version

# The lead gate (toolchain-check, mk/toolchain.mk) lists its scripts by hand: parse and test the delivery scripts with it.
toolchain-check: deliver-check
deliver-check:
	@for f in scripts/arms.sh scripts/apple-credentials.sh scripts/verify-signature.sh scripts/mac-sign.sh scripts/mac-deploy.sh scripts/mac-notarize.sh scripts/lab-verify.sh scripts/deliver.test.sh; do bash -n "$$f" || exit 1; done
	@if command -v shellcheck >/dev/null 2>&1; then shellcheck -S warning scripts/arms.sh scripts/apple-credentials.sh scripts/verify-signature.sh scripts/mac-sign.sh scripts/mac-deploy.sh scripts/mac-notarize.sh scripts/lab-verify.sh scripts/deliver.test.sh || exit 1; fi
	@scripts/deliver.test.sh
