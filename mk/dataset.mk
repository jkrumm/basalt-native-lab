# Dataset targets (nl-spike-dataset). Images live outside git in LAB_DATASET_DIR, else $(BASALT_LAB_HOME)/dataset/images
# (default ~/BasaltLab).
.PHONY: dataset-manifest dataset-fetch dataset-verify dataset-phone

dataset-manifest: ## Rebuild dataset/manifest.json and ATTRIBUTION.md from the Open Images lists (downloads the kept images)
	bun dataset/scripts/build-manifest.ts

dataset-fetch: ## Download the manifest's missing images, each checked by sha256
	bun dataset/scripts/fetch.ts

dataset-verify: ## Check every manifest image on disk: size, sha256 and licence; exit 1 on any mismatch
	bun dataset/scripts/verify.ts

dataset-phone: ## Copy the fetched dataset into the iPhone apps' App Group (a phone that is away is a note, exit 0)
	scripts/dataset-phone.sh
