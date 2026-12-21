# Delivery spike (nl-spike-delivery): build, sign, push and notarize the hello app. MACBOOK_SSH is the dev host's ssh alias for
# the MacBook; it is read from the environment, never committed.
APPLE_SLOT ?= factory slot run --name basalt-native-lab-apple --
DELIVERY_VERSION ?= 0.0.1
DELIVERY_OUT ?= build/delivery

.PHONY: delivery-build delivery-push delivery-notarize-submit delivery-notarize-poll

delivery-build: ## Hello app, Developer ID signed with the hardened runtime, zipped (inside the Apple slot)
	$(APPLE_SLOT) spikes/delivery/build.sh $(DELIVERY_VERSION) $(DELIVERY_OUT)

delivery-push: ## Drop the zip into the MacBook's watched inbox (the watcher installs it)
	macbook-file put $(DELIVERY_OUT)/hello-$(DELIVERY_VERSION).zip --into basalt-lab

delivery-notarize-submit: ## Upload only, inside the Apple slot
	$(APPLE_SLOT) spikes/delivery/notarize.sh submit $(DELIVERY_OUT)/hello-$(DELIVERY_VERSION).zip $(DELIVERY_OUT)/notary

delivery-notarize-poll: ## Wait for the verdict outside the slot
	spikes/delivery/notarize.sh poll $(DELIVERY_OUT)/notary
