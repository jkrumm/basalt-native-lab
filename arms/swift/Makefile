# The arm's release recipe, run by scripts/mac-deploy.sh as `make -C arms/swift release ARM=swift-mac` inside the Apple slot.
# It leaves the built, ad-hoc signed .app at app_path of arm.toml; the delivery scripts stamp and Developer ID sign it.
# Until the swift shell row builds the real app this builds the hello twin.
#
# The device recipe is run by scripts/ios-deploy.sh as `make -C arms/swift device ARM=swift-ios LAB_VERSION=<0.1.N> LAB_SHA=<sha>`
# inside the Apple slot. It leaves the development-signed iPhone .app at the app_path of arm-ios.toml with that version
# (CFBundleShortVersionString) and LabSha in its Info.plist: an iOS bundle is stamped by the build, a stamp after signing would
# break the signature.
.PHONY: release device
release:
	./hello/build.sh mac

device:
	./hello/build.sh ios
