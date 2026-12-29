# The arm's recipe for delivery (arms/README.md): scripts/ios-deploy.sh runs `device` inside the Apple slot with
# LAB_VERSION and LAB_SHA, which the build stamps. The work is mk/nitro.mk's.
.PHONY: device
device:
	$(MAKE) -C ../.. nitro-device$(if $(filter %-hello,$(ARM)), LAB_HELLO=1)
