# The Swift arm (nl-swift-mac-shell): one XcodeGen project for the Mac and the iPhone (arms/swift). Apple steps run through
# scripts/apple-slot; the core's Swift package comes from ffi-xcframework.
SWIFT_DIR := arms/swift
SWIFT_SLOT := scripts/apple-slot
SWIFT_XCB := xcodebuild -quiet -project $(SWIFT_DIR)/BasaltLab.xcodeproj -derivedDataPath $(SWIFT_DIR)/build/dd -destination platform=macOS,arch=arm64 CODE_SIGNING_ALLOWED=NO
# The pinned simulator of the iPhone targets; snapshots and tests only, never a measured number.
SWIFT_SIM ?= iPhone 17
SWIFT_SIM_XCB := xcodebuild -quiet -project $(SWIFT_DIR)/BasaltLab.xcodeproj -derivedDataPath $(SWIFT_DIR)/build/dd -destination 'platform=iOS Simulator,name=$(SWIFT_SIM),arch=arm64' CODE_SIGNING_ALLOWED=NO
SWIFT_SHOTS := /tmp/swift-phone-shots
SWIFT_SHOTS_LOG := $(SWIFT_DIR)/build/swift-snap-phone.log
# Compile jobs of the test targets. Uncapped, a cold one runs a swift-frontend per core and takes the check past its
# 2048 MiB budget. Builds take apple-slot's cap
# (APPLE_JOBS, default 4), which kpi-build turns off: their seconds are a lab figure (PROTOCOL.md section 2).
TEST_JOBS ?= 4
# Without it a red run collects diagnostics for up to ten minutes while it holds the Apple slot.
NO_DIAG := -collect-test-diagnostics never
SWIFT_SOURCES := $(SWIFT_DIR)/LabMac $(SWIFT_DIR)/LabMacTests $(SWIFT_DIR)/LabPhone $(SWIFT_DIR)/LabPhoneTests $(SWIFT_DIR)/testability $(SWIFT_DIR)/Packages/LabKit/Package.swift $(SWIFT_DIR)/Packages/LabKit/Sources/LabKit $(SWIFT_DIR)/Packages/LabKit/Tests

.PHONY: swift-debug-mac swift-build-ios-unsigned swift-generate swift-build-mac swift-build-mac-hello swift-test swift-snap swift-device swift-lint swift-snap-test swift-build-phone swift-test-phone swift-snap-phone swift-testability

swift-generate: ffi-xcframework ## Write arms/swift/BasaltLab.xcodeproj from project.yml
	cd $(SWIFT_DIR) && xcodegen generate --spec project.yml --quiet

swift-build-mac: swift-generate ## Release build of the Mac app, ad-hoc signed, at arms/swift/build/Release
	$(SWIFT_SLOT) --build $(SWIFT_XCB) -scheme LabMac -configuration Release build
	@$(call swift-bundle,Basalt Lab)

swift-build-mac-hello: swift-generate ## The hello twin of the Mac app
	$(SWIFT_SLOT) --build $(SWIFT_XCB) -scheme LabMacHello -configuration Release build
	@$(call swift-bundle,Basalt Lab Hello Swift)

# The two recipes of scripts/kpi-build.sh: the incremental Mac build, and the iPhone app for a generic device, unsigned.
swift-debug-mac: swift-generate ## Debug build of the Mac app
	$(SWIFT_SLOT) --build $(SWIFT_XCB) -scheme $(or $(SCHEME),LabMac) -configuration Debug build

CONFIG ?= Release
swift-build-ios-unsigned: swift-generate ## The iPhone app for a device, unsigned (CONFIG=Release|Debug)
	$(SWIFT_SLOT) --build xcodebuild -quiet -project $(SWIFT_DIR)/BasaltLab.xcodeproj -derivedDataPath $(SWIFT_DIR)/build/dd \
	  -destination generic/platform=iOS CODE_SIGNING_ALLOWED=NO -scheme $(or $(SCHEME),LabPhone) -configuration $(CONFIG) build

swift-bundle = rm -rf "$(SWIFT_DIR)/build/Release/$(1).app" && mkdir -p $(SWIFT_DIR)/build/Release && \
	ditto "$(SWIFT_DIR)/build/dd/Build/Products/Release/$(1).app" "$(SWIFT_DIR)/build/Release/$(1).app" && \
	codesign --force --sign - "$(SWIFT_DIR)/build/Release/$(1).app"

# The two app suites compile beside other Apple work (`--build`) and hold the Apple slot only while they run: LabMacTests is
# hosted by the app and shares one scratch home, LabPhoneTests needs the host's simulator.
swift-test: swift-generate ## LabKit's tests and LabMacTests
	$(SWIFT_SLOT) --build swift test --jobs $(TEST_JOBS) --package-path $(SWIFT_DIR)/Packages/LabKit
	$(SWIFT_SLOT) --build $(SWIFT_XCB) -jobs $(TEST_JOBS) -scheme LabMac -configuration Debug build-for-testing
	$(SWIFT_SLOT) $(SWIFT_XCB) -scheme LabMac -configuration Debug test-without-building $(NO_DIAG)

swift-snap: swift-generate ## Every screen in light and dark as PNGs: APP_SNAPSHOT=<dir> make swift-snap (needs the GUI session)
	@test -n "$$APP_SNAPSHOT" || { echo "swift-snap: APP_SNAPSHOT=<dir> is required" >&2; exit 2; }
	$(SWIFT_SLOT) --build $(SWIFT_XCB) -scheme LabMac -configuration Debug build
	$(SWIFT_SLOT) scripts/swift-snap.sh "$(SWIFT_DIR)/build/dd/Build/Products/Debug/Basalt Lab.app/Contents/MacOS/Basalt Lab"

swift-build-phone: swift-generate ## LabPhone and its hello twin for the iOS simulator, unsigned
	$(SWIFT_SLOT) --build $(SWIFT_SIM_XCB) -scheme LabPhone -configuration Release build
	$(SWIFT_SLOT) --build $(SWIFT_SIM_XCB) -scheme LabPhoneHello -configuration Release build

# Boots the simulator first: xcodebuild shuts down one it booted itself, and each boot costs the host minutes of load.
swift-test-phone: swift-generate ## LabPhoneTests on the pinned simulator
	$(SWIFT_SLOT) --build $(SWIFT_SIM_XCB) -jobs $(TEST_JOBS) -scheme LabPhone -configuration Debug build-for-testing
	$(SWIFT_SLOT) --sim sh -c 'xcrun simctl bootstatus "$(SWIFT_SIM)" -b >/dev/null && exec "$$@"' sh \
	  $(SWIFT_SIM_XCB) -scheme LabPhone -configuration Debug test-without-building $(NO_DIAG)

swift-snap-phone: swift-generate ## Every iPhone screen in light and dark as PNGs in /tmp/swift-phone-shots (simulator)
	$(SWIFT_SLOT) --build $(SWIFT_SIM_XCB) -scheme LabPhone -configuration Debug build
	@rm -rf $(SWIFT_SHOTS)
	$(SWIFT_SLOT) --sim sh -c 'xcrun simctl bootstatus "$(SWIFT_SIM)" -b >/dev/null && \
	  xcrun simctl install "$(SWIFT_SIM)" "$(SWIFT_DIR)/build/dd/Build/Products/Debug-iphonesimulator/Basalt Lab.app" && \
	  SIMCTL_CHILD_APP_SNAPSHOT=$(SWIFT_SHOTS) SIMCTL_CHILD_LAB_DATASET_DIR="$${LAB_DATASET_DIR:-$${BASALT_LAB_HOME:-$$HOME/BasaltLab}/dataset/images}" \
	  xcrun simctl launch --console-pty --terminate-running-process "$(SWIFT_SIM)" com.jkrumm.basaltlab.swift.ios --lab-reset' \
	  >$(SWIFT_SHOTS_LOG) 2>&1; rc=$$?; cat $(SWIFT_SHOTS_LOG); exit $$rc
# A lab that failed to open leaves all 8 PNGs and simctl drops the app's exit code, so the app's own words are the verdict.
	@! grep -q '^TEST RUN failed' $(SWIFT_SHOTS_LOG) || { echo "swift-snap-phone: the app reported a failed test run" >&2; exit 1; }
	@n=$$(ls $(SWIFT_SHOTS)/*.png 2>/dev/null | wc -l | tr -d ' '); [ "$$n" = 8 ] || { echo "swift-snap-phone: $$n of 8 PNGs" >&2; exit 1; }

swift-testability: ## Every testability command of both Swift arms once (testability/headless.sh), as arm-check runs them
	set -e; h=$(SWIFT_DIR)/testability/headless.sh; for p in mac ios; do $$h $$p prepare; \
	  for v in tree a11y input; do $$h $$p $$v >/dev/null; echo "$$p $$v ok"; done; done; \
	  LAB_SHOT=$$(mktemp -u).png; export LAB_SHOT; $$h mac screenshot; test -s "$$LAB_SHOT"; rm -f "$$LAB_SHOT"

swift-device: swift-generate ## Development-signed iPhone build of LabPhone (delivery's make arm-device)
	$(SWIFT_SLOT) $(SWIFT_DIR)/device.sh

swift-lint: ## swift format (strict) over the arm (not the linked generated tokens), and arm.toml's [swift-ios] against arm-ios.toml
	@bash -n $(SWIFT_DIR)/device.sh
	@swift format lint --strict $$(find $(SWIFT_SOURCES) -type f -name '*.swift')
	@for k in id bundle_id photos; do \
	  [ "$$(awk -v k=$$k '/^\[swift-ios\]/{t=1} t && $$1==k {print $$3; exit}' $(SWIFT_DIR)/arm.toml)" = "$$(awk -v k=$$k '$$1==k {print $$3; exit}' $(SWIFT_DIR)/arm-ios.toml)" ] || \
	    { echo "swift-lint: $$k differs between arm.toml [swift-ios] and arm-ios.toml" >&2; exit 1; }; \
	done

check-fast: swift-lint swift-snap-test
swift-snap-test: ## Hermetic test of swift-snap's refusals
	@bash -n scripts/swift-snap.sh
	@if command -v shellcheck >/dev/null 2>&1; then shellcheck -S warning scripts/swift-snap.sh scripts/swift-snap.test.sh || exit 1; fi
	@scripts/swift-snap.test.sh
.PHONY: gate-swift-mac
gate-swift-mac:
	@FFI_KEEP=1 scripts/changed.sh swift-mac -- $(MAKE) --no-print-directory swift-test
check check-branch: gate-swift-mac
.PHONY: gate-swift-phone
gate-swift-phone:
	@FFI_KEEP=1 scripts/changed.sh swift-phone -- $(MAKE) --no-print-directory swift-test-phone
check check-branch: gate-swift-phone
.PHONY: gate-swift-testability
gate-swift-testability:
	@FFI_KEEP=1 scripts/changed.sh swift-testability -- $(MAKE) --no-print-directory swift-testability
check check-branch: gate-swift-testability
