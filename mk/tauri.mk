# Tauri arm (nl-spike-tauri). `make tauri-spike` builds the cef and wry hello twins in the Apple slot and prints the result lines.
# Until scripts/apple-slot lands, the host-wide lock is the factory slot of that name.
APPLE_SLOT := $(shell test -x scripts/apple-slot && echo scripts/apple-slot || echo factory slot run --name basalt-native-lab-apple --)

.PHONY: tauri-spike
tauri-spike: ## Build, sign and probe both Tauri hello twins (slow: CEF compiles)
	$(APPLE_SLOT) scripts/tauri-spike.sh
