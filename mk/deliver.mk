# Delivery of the Mac arms (nl-deliver-mac): sign each changed arm with Developer ID and push it to the MacBook,
# notarize at a campaign tag, and read back what the MacBook holds. The MacBook side is its installer (docs/macbook.md of the
# dotfiles). ARMS=id,id limits any of these to those arms (ids from arms/*/arm*.toml).
# The iPhone arms (nl-deliver-ios): deploy also installs each changed one on the paired iPhone with devicectl, development
# signed; an unreachable phone is recorded as skipped in XDG_STATE_HOME/basalt-lab/deploy-ios.jsonl and never fails the deploy.
.PHONY: mac-hold mac-release outbox-setup outbox-teardown outbox-flush deploy deploy-mac deploy-ios arm-release arm-device notarize verify version deliver-check

comma := ,

deploy: ## The Mac part (deploy-mac), then the iPhone part (deploy-ios); ARMS=ids may mix both, FORCE=1; the Mac part decides the exit code
	@rc=0; scripts/deploy.sh $(subst $(comma), ,$(ARMS)) || rc=$$?; scripts/target-seed.sh refresh || true; exit $$rc

deploy-mac: ## Build, Developer ID sign and push every Mac arm that differs from the MacBook's installed.json (ARMS=ids, FORCE=1)
	@scripts/mac-deploy.sh run $(subst $(comma), ,$(ARMS))

deploy-ios: ## Build, development sign and devicectl-install every iPhone arm that differs from the paired iPhone's; skips and records when it is away (ARMS=ids, FORCE=1, LAB_DEVICE=<id>|none)
	@scripts/ios-deploy.sh run $(subst $(comma), ,$(ARMS))

outbox-flush: ## Push what waits in the delivery outbox to the MacBook; an away MacBook keeps it
	@scripts/mac-deploy.sh flush

mac-hold: ## Keep every Mac app in the outbox on this host until mac-release, while the MacBook's apps are compared (REASON=text)
	@test -n "$$REASON" || { echo "mac-hold: REASON=<why> is required" >&2; exit 2; }
	@scripts/mac-deploy.sh hold "$$REASON"

mac-release: ## Lift mac-hold
	@scripts/mac-deploy.sh release-hold

outbox-setup: ## Install the LaunchAgent that runs outbox-flush every 600 s from the main checkout (once per host)
	@scripts/outbox-setup.sh

outbox-teardown: ## Remove that LaunchAgent
	@scripts/outbox-setup.sh teardown

arm-release: ## Run one arm's release recipe in the Apple slot and stamp its version and LabSha (ARM=id)
	@test -n "$(ARM)" || { echo "arm-release: ARM=<arm id> is required" >&2; exit 2; }
	@scripts/mac-deploy.sh release $(ARM)

arm-device: ## Run one iPhone arm's device recipe and stamp its version and LabSha (ARM=id)
	@test -n "$(ARM)" || { echo "arm-device: ARM=<arm id> is required" >&2; exit 2; }
	@scripts/ios-deploy.sh device $(ARM)

notarize: ## Notarize, staple and push the Mac arms of a campaign tag, results/<tag>/notarize.json (TAG=campaign-<n>, ARMS=ids)
	@test -n "$(TAG)" || { echo "notarize: TAG=campaign-<n> is required" >&2; exit 2; }
	@scripts/mac-notarize.sh $(TAG) $(subst $(comma), ,$(ARMS))

verify: ## Print each arm as the MacBook and the iPhone hold it; fails when a Mac arm is stale; an arm in the outbox or being deployed, and an away MacBook or iPhone, are pending
	@scripts/lab-verify.sh $(subst $(comma), ,$(ARMS))

version: ## The LabSha of the newest build waiting in the outbox, else of the newest install on the MacBook
	@scripts/lab-verify.sh version

# The lead gate (toolchain-check, mk/toolchain.mk) lists its scripts by hand: parse and test the delivery scripts with it.
toolchain-check: deliver-check
deliver-check:
	@for f in scripts/arms.sh scripts/apple-credentials.sh scripts/verify-signature.sh scripts/mac-sign.sh scripts/mac-deploy.sh scripts/mac-notarize.sh scripts/lab-verify.sh scripts/lab-outbox.sh scripts/outbox-setup.sh scripts/ios-deploy.sh scripts/deploy.sh scripts/deliver.test.sh; do bash -n "$$f" || exit 1; done
	@if command -v shellcheck >/dev/null 2>&1; then shellcheck -S warning scripts/arms.sh scripts/apple-credentials.sh scripts/verify-signature.sh scripts/mac-sign.sh scripts/mac-deploy.sh scripts/mac-notarize.sh scripts/lab-verify.sh scripts/lab-outbox.sh scripts/outbox-setup.sh scripts/ios-deploy.sh scripts/deploy.sh scripts/deliver.test.sh || exit 1; fi
	@scripts/changed.sh delivery -- scripts/deliver.test.sh
	@[ ! -f "$$HOME/SourceRoot/dotfiles/scripts/mini-registry.ts" ] || bun "$$HOME/SourceRoot/dotfiles/scripts/mini-registry.ts" lint
