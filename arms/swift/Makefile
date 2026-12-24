# The arm's recipes, run inside the Apple slot by the delivery scripts (arms/README.md). The work is mk/swift.mk's.
#
# release (scripts/mac-deploy.sh) leaves the ad-hoc signed Mac app at app_path of arm.toml; delivery stamps and signs it.
# device (scripts/ios-deploy.sh, with LAB_VERSION=<0.1.N> LAB_SHA=<sha>) leaves the development-signed iPhone app at the
# app_path of arm-ios.toml: an iOS bundle is stamped by the build, a stamp after signing would break the signature.
.PHONY: release device
release:
	$(MAKE) -C ../.. swift-build-mac$(if $(filter %-hello,$(ARM)),-hello)

device:
	$(MAKE) -C ../.. swift-device$(if $(filter %-hello,$(ARM)), SCHEME=LabPhoneHello)
