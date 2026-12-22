# owner lane: agent notes

The owner lane kit (docs/PROTOCOL.md section 1): what runs and is rated on the MacBook. Targets are in `mk/harness.mk`.

- `make deploy-kit [CAMPAIGN=c]` pushes `tool-owner-kit-<version>.zip` from a clean checkout. The kit is no checkout: `stamp.json` stands in for git in `sampler env`, and `core-shas` lists the commits an installed arm may be built from, so redeploy arms and kit after a `core/` change. It then pushes `tool-lab-<version>.zip`: the release `lab` as `lab-bin`, the `tool-lab` wrapper as `lab` and `dataset/manifest.json`, from which the installer fetches and verifies the photos.
- On the MacBook "Start owner run.command" runs `lab-owner-run <c>` and opens the landing page in `~/BasaltLab/owner/<c>/`. The script runs under `/bin/bash` 3.2.
- The pages are classic scripts without a build, because they open from `file://`; their logic hangs on `globalThis` so that `bun test ./harness/owner/tests` (in `check-fast`) can load it.
- `make rating-set CAMPAIGN=c` reads `results/c/frames/{mac,phone}`. The key `results/c/rating/rating-key.json` never leaves the dev host, and the set names no arm.
- `make collect-owner CAMPAIGN=c [DRY=1]` replaces `results/c/owner` and packs.
