# Expo spike (nl-spike-expo): the hello app on the iPhone through ubrn. Apple steps run through scripts/apple-slot.
EXPO_HELLO := arms/expo/hello/build.sh

.PHONY: expo-core expo-prebuild expo-ios expo-ios-run expo-all expo-hello-check expo-hello-types

expo-hello-check: ## Expo hello: the build script parses, the SDK pin is exact
	@bash -n $(EXPO_HELLO)
	@test "$$(jq -r '.dependencies["react-native"]' arms/expo/hello/package.json | grep -Ec '^[0-9]+\.[0-9]+\.[0-9]+$$')" = 1

# Apart from expo-static, which a step host may run: the install and the generated core it needs exist only in a checkout.
expo-hello-types: ## Expo hello: TypeScript is clean where it is installed
	@if [ -d arms/expo/hello/node_modules ] && [ -f arms/expo/hello/modules/hello-core/src/index.tsx ]; then cd arms/expo/hello && ./node_modules/.bin/tsc --noEmit; fi
check-fast: expo-hello-types

expo-core: ## hello-core at uniffi 0.31 through ubrn: XCFramework, bindings, turbo module
	$(SLOT) --build $(EXPO_HELLO) core

expo-prebuild: ## expo prebuild --platform ios
	$(SLOT) $(EXPO_HELLO) prebuild

expo-ios: ## Development-signed Release build for the paired iPhone
	$(SLOT) $(EXPO_HELLO) ios

expo-ios-run: ## Install on the paired iPhone, launch with --console, expect the core string and four themes
	$(SLOT) $(EXPO_HELLO) ios-run

expo-all: ## core, prebuild, ios, timed
	$(SLOT) $(EXPO_HELLO) all

# The arm (nl-expo-shell, arms/expo/lab). expo-static needs nothing installed (check-fast); expo-app-check builds the core's
# React Native package, so it is a suite of check-branch (gate-expo).
EXPO_ARM := arms/expo
EXPO_APP := $(EXPO_ARM)/lab
EXPO_PORT := $(EXPO_APP)/modules/lab-port

.PHONY: expo-check expo-static expo-app-check expo-app-suite gate-expo expo-build expo-device

expo-check: expo-static expo-hello-types expo-app-check ## The Expo arm: script and pin checks, TypeScript, tests, expo-doctor

expo-static: expo-hello-check
	@bash -n $(EXPO_ARM)/build.sh
	@if command -v shellcheck >/dev/null 2>&1; then shellcheck -S warning $(EXPO_ARM)/build.sh || exit 1; fi
	@! jq -r '.dependencies + .devDependencies | to_entries[] | select(.value | startswith("file:") | not) | .value' $(EXPO_APP)/package.json | grep -Ev '^[0-9]+\.[0-9]+\.[0-9]+(-[0-9]+)?$$' || { echo "expo-static: a dependency is not pinned exactly" >&2; exit 1; }

expo-app-check:
	$(EXPO_ARM)/build.sh prepare
	@scripts/step.sh expo-app expo-app-suite

# What follows the prepare, in one test slot; the prepare takes the Apple slots it needs itself, so it stays outside.
expo-app-suite:
	cd $(EXPO_APP) && ./node_modules/.bin/tsc --noEmit
	cd $(EXPO_APP) && bun test tests src
	@mkdir -p $(EXPO_ARM)/build
	swiftc -swift-version 5 -o $(EXPO_ARM)/build/lab-port-test $(EXPO_PORT)/ios/Stamps.swift $(EXPO_PORT)/ios/Footprint.swift $(EXPO_PORT)/Tests/main.swift
	$(EXPO_ARM)/build/lab-port-test
	cd $(EXPO_APP) && bunx expo-doctor@1.21.9

gate-expo:
	@scripts/changed.sh expo -- $(MAKE) --no-print-directory expo-app-check
check check-branch: gate-expo
.PHONY: gate-expo-testability
gate-expo-testability:
	@scripts/changed.sh expo-testability -- scripts/step.sh expo-testability expo-testability
check check-branch: gate-expo-testability

expo-testability: ## Every testability command of the Expo arm once (testability/headless.sh), as arm-check runs them
	set -e; h=$(EXPO_ARM)/testability/headless.sh; $$h prepare; for v in tree a11y input; do $$h $$v >/dev/null; echo "$$v ok"; done
.PHONY: expo-testability

expo-build: ## Release build of the Expo app for the simulator (compile only: no Apple slot)
	scripts/apple-slot --build $(EXPO_ARM)/build.sh sim

expo-device: ## Development-signed iPhone build of the Expo app (delivery's make arm-device)
	scripts/apple-slot $(EXPO_ARM)/build.sh device
