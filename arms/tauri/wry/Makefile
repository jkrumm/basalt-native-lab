# The arm's release recipe, run by scripts/mac-deploy.sh as `make -C arms/tauri/wry release ARM=tauri-wry` inside the Apple slot.
# It leaves the built, unsigned .app at app_path of arm.toml; the delivery scripts stamp and Developer ID sign it.
.PHONY: release
release:
	$(if $(filter %-hello,$(ARM)),LAB_HELLO=1 )../../../scripts/tauri-build.sh wry
