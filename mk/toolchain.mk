# Toolchain spike (nl-spike-toolchain): the hello core and the Swift hello apps. Apple steps run through scripts/apple-slot.
HELLO := arms/swift/hello/build.sh
SLOT := scripts/apple-slot

# Dev and test builds carry no debuginfo: it is most of a worktree's target/, and one exists per live lead. Release
# builds, what is measured, are untouched. CARGO_PROFILE_DEV_DEBUG=2 in the environment turns it back on.
export CARGO_PROFILE_DEV_DEBUG ?= 0

.PHONY: apple-slot-test toolchain-check hello-core-test gate-hello hello-core hello-mac hello-ios hello-ios-run toolchain-time

check-fast: apple-slot-test

apple-slot-test: ## The Apple slot wrapper, with stub commands
	@if command -v shellcheck >/dev/null 2>&1; then shellcheck -S warning scripts/apple-slot scripts/apple-slot.test.sh scripts/xcode-shim/xcodebuild || exit 1; fi
	@scripts/changed.sh lock -- scripts/apple-slot.test.sh

toolchain-check: ## Scripts parse
	@for f in scripts/apple-slot scripts/xcode-shim/xcodebuild scripts/lab-doctor.sh scripts/lab-env.sh scripts/lab-device.sh scripts/doctor.d/*.sh $(HELLO) spikes/hello-core/time.sh; do bash -n "$$f" || exit 1; done

hello-core-test: ## Tests of spikes/hello-core (under a factory slot where there is one; CI runs this too)
	@. scripts/lab-env.sh; if command -v factory >/dev/null 2>&1; then factory slot run --name basalt-native-lab-check -- cargo test --locked --manifest-path spikes/hello-core/Cargo.toml; else cargo test --locked --manifest-path spikes/hello-core/Cargo.toml; fi

gate-hello:
	@scripts/changed.sh hello -- $(MAKE) --no-print-directory hello-core-test

hello-core: ## Static libs, Swift bindings, XCFramework
	$(SLOT) --build $(HELLO) core

hello-mac: ## SwiftPM Mac hello, run once
	$(SLOT) $(HELLO) mac

hello-ios: ## Development-signed iPhone hello build
	$(SLOT) $(HELLO) ios

hello-ios-run: ## Install on the paired iPhone, launch with --console, screenshot
	$(SLOT) $(HELLO) ios-run

toolchain-time: ## Clean hello-core build time, sccache off and on
	$(SLOT) spikes/hello-core/time.sh
