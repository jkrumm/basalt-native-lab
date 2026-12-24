# The arm's recipes, run inside the Apple slot by the delivery scripts (arms/README.md). The work is mk/rune.mk's.
#
# release (scripts/mac-deploy.sh) leaves the ad-hoc signed Mac app at app_path of arm.toml; delivery stamps and signs it.
# device (scripts/ios-deploy.sh, with LAB_VERSION=<0.1.N> LAB_SHA=<sha>) leaves the development-signed iPhone app at the
# app_path of arm-ios.toml, stamped by the build.
.PHONY: release device
release:
	$(MAKE) -C ../.. rune-$(if $(filter %-hello,$(ARM)),hello-)build

device:
	$(MAKE) -C ../.. rune-ios-build TARGET=device$(if $(filter %-hello,$(ARM)), PKG=lab-rune-hello)
