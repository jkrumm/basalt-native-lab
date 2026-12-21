# Tauri arm (nl-spike-tauri). `make tauri-spike` builds the cef and wry hello twins in the Apple slot and prints the result lines.
.PHONY: tauri-spike
tauri-spike: ## Build, sign and probe both Tauri hello twins (slow: CEF compiles)
	scripts/apple-slot scripts/tauri-spike.sh
