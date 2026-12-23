# Expo spike (nl-spike-expo): the hello app on the iPhone through ubrn. Apple steps run through scripts/apple-slot.
EXPO_HELLO := arms/expo/hello/build.sh

.PHONY: expo-core expo-prebuild expo-ios expo-ios-run expo-all expo-check

expo-check: ## Expo hello: the build script parses, the SDK pin is exact, TypeScript is clean when installed
	@bash -n $(EXPO_HELLO)
	@test "$$(jq -r '.dependencies["react-native"]' arms/expo/hello/package.json | rg -c '^[0-9]+\.[0-9]+\.[0-9]+$$')" = 1
	@if [ -d arms/expo/hello/node_modules ] && [ -f arms/expo/hello/modules/hello-core/src/index.tsx ]; then cd arms/expo/hello && ./node_modules/.bin/tsc --noEmit; fi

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
