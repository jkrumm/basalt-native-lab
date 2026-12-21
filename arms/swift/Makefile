# The arm's release recipe, run by scripts/mac-deploy.sh as `make -C arms/swift release ARM=swift-mac` inside the Apple slot.
# It leaves the built, ad-hoc signed .app at app_path of arm.toml; the delivery scripts stamp and Developer ID sign it.
# Until the swift shell row builds the real app this builds the hello twin.
.PHONY: release
release:
	./hello/build.sh mac
