# The Swift arm (nl-swift-mac-shell): one XcodeGen project for the Mac and the iPhone (arms/swift). Apple steps run through
# scripts/apple-slot; the core's Swift package comes from ffi-xcframework.
SWIFT_DIR := arms/swift
SWIFT_SLOT := scripts/apple-slot
SWIFT_XCB := xcodebuild -quiet -project $(SWIFT_DIR)/BasaltLab.xcodeproj -derivedDataPath $(SWIFT_DIR)/build/dd -destination platform=macOS,arch=arm64 CODE_SIGNING_ALLOWED=NO
SWIFT_SOURCES := $(SWIFT_DIR)/LabMac $(SWIFT_DIR)/LabMacTests $(SWIFT_DIR)/LabPhone $(SWIFT_DIR)/Packages/LabKit/Package.swift $(SWIFT_DIR)/Packages/LabKit/Sources/LabKit $(SWIFT_DIR)/Packages/LabKit/Tests

.PHONY: swift-generate swift-build-mac swift-build-mac-hello swift-test swift-snap swift-device swift-lint

swift-generate: ffi-xcframework ## Write arms/swift/BasaltLab.xcodeproj from project.yml
	cd $(SWIFT_DIR) && xcodegen generate --spec project.yml --quiet

swift-build-mac: swift-generate ## Release build of the Mac app, ad-hoc signed, at arms/swift/build/Release
	$(SWIFT_SLOT) $(SWIFT_XCB) -scheme LabMac -configuration Release build
	@$(call swift-bundle,Basalt Lab)

swift-build-mac-hello: swift-generate ## The hello twin of the Mac app
	$(SWIFT_SLOT) $(SWIFT_XCB) -scheme LabMacHello -configuration Release build
	@$(call swift-bundle,Basalt Lab Hello Swift)

swift-bundle = rm -rf "$(SWIFT_DIR)/build/Release/$(1).app" && mkdir -p $(SWIFT_DIR)/build/Release && \
	ditto "$(SWIFT_DIR)/build/dd/Build/Products/Release/$(1).app" "$(SWIFT_DIR)/build/Release/$(1).app" && \
	codesign --force --sign - "$(SWIFT_DIR)/build/Release/$(1).app"

swift-test: swift-generate ## LabKit's tests and LabMacTests
	$(SWIFT_SLOT) swift test --package-path $(SWIFT_DIR)/Packages/LabKit
	$(SWIFT_SLOT) $(SWIFT_XCB) -scheme LabMac -configuration Debug test

swift-snap: swift-generate ## Every screen in light and dark as PNGs: APP_SNAPSHOT=<dir> make swift-snap (needs the GUI session)
	@test -n "$$APP_SNAPSHOT" || { echo "swift-snap: APP_SNAPSHOT=<dir> is required" >&2; exit 2; }
	$(SWIFT_SLOT) $(SWIFT_XCB) -scheme LabMac -configuration Debug build
	@tmp=$$(mktemp -d) && trap 'rm -rf "$$tmp"' EXIT && LAB_DB="$$tmp/lab.db" "$(SWIFT_DIR)/build/dd/Build/Products/Debug/Basalt Lab.app/Contents/MacOS/Basalt Lab"

swift-device: swift-generate ## Development-signed iPhone build of LabPhone (delivery's make arm-device)
	$(SWIFT_SLOT) $(SWIFT_DIR)/device.sh

swift-lint: ## swift format (strict) over the arm (not the linked generated tokens), and arm.toml's [swift-ios] against arm-ios.toml
	@bash -n $(SWIFT_DIR)/device.sh
	@swift format lint --strict $$(find $(SWIFT_SOURCES) -type f -name '*.swift')
	@for k in id bundle_id photos; do \
	  [ "$$(awk -v k=$$k '/^\[swift-ios\]/{t=1} t && $$1==k {print $$3; exit}' $(SWIFT_DIR)/arm.toml)" = "$$(awk -v k=$$k '$$1==k {print $$3; exit}' $(SWIFT_DIR)/arm-ios.toml)" ] || \
	    { echo "swift-lint: $$k differs between arm.toml [swift-ios] and arm-ios.toml" >&2; exit 1; }; \
	done

check-fast: swift-lint
check: swift-test
