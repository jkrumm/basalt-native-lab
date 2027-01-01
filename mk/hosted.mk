# The Apple suites of the landing gate run on GitHub's hosted Macs (scripts/hosted.sh), not on the dev host. Signed builds and
# measured runs stay here. `make apple` and `make build` are the local hand start.
.PHONY: hosted gate-hosted apple build hosted-test

hosted: gate-hosted ## Start the hosted workflows for the Apple parts this branch touches and wait for them (commit first)

gate-hosted:
	@scripts/hosted.sh
check check-branch: gate-hosted

apple: export LAB_ALL := 1
apple: gate-nsh gate-core-apple gate-ffi gate-swift-mac gate-swift-phone gate-swift-testability gate-labdrive gate-tauri gate-expo gate-nitro gate-nitro-testability gate-rune ## Every Apple suite on this host, by hand (long; Apple slot)

build: swift-build-mac swift-build-phone rune-build rune-ios-build expo-build nitro-build ## Release builds of the arms on this host, by hand
	scripts/apple-slot --build $(MAKE) --no-print-directory nsh-package (the Tauri arm: make tauri-build ARM=cef|wry)

check-fast: hosted-test
hosted-test: ## Hermetic test of the hosted runs: stub gh, which workflows a change starts
	@for f in scripts/hosted.sh scripts/hosted.test.sh; do bash -n "$$f" || exit 1; done
	@if command -v shellcheck >/dev/null 2>&1; then shellcheck -S warning scripts/hosted.sh scripts/hosted.test.sh || exit 1; fi
	@scripts/changed.sh hosted -- scripts/hosted.test.sh
