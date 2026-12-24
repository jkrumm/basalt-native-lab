# The arm's recipe for delivery (arms/README.md): scripts/ios-deploy.sh runs `device` inside the Apple slot with
# LAB_VERSION and LAB_SHA, which the prebuild stamps (lab/app.config.js). The work is mk/expo.mk's.
.PHONY: device
device:
	$(MAKE) -C ../.. expo-device$(if $(filter %-hello,$(ARM)), LAB_HELLO=1)
