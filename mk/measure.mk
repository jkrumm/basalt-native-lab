# One official campaign (docs/PROTOCOL.md section 3): scripts/campaign.sh. It takes no slot itself; its steps take their own.
.PHONY: campaign campaign-test

campaign: ## One part of a campaign: make campaign STEP=freeze|prepare|mac|phone|builds|close TAG=campaign-<n> (another tag is a snapshot)
	@scripts/campaign.sh "$(STEP)" "$(TAG)"

check-fast: campaign-test
campaign-test: ## Hermetic test of the campaign script: stand-in make, labdrive and sampler
	@for f in scripts/campaign.sh scripts/campaign.test.sh; do bash -n "$$f" || exit 1; done
	@if command -v shellcheck >/dev/null 2>&1; then shellcheck -S warning scripts/campaign.sh scripts/campaign.test.sh || exit 1; fi
	@scripts/campaign.test.sh
