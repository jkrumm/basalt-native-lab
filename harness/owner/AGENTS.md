# owner lane: agent notes

The owner lane kit (docs/PROTOCOL.md section 1): what runs and is rated on the MacBook. Targets are in `mk/harness.mk`.

- `make deploy-kit [CAMPAIGN=c]` pushes `tool-owner-kit-<version>.zip` from a clean checkout. The kit is no checkout: `stamp.json` stands in for git in `sampler env`, and `core-shas` lists the commits an installed arm may be built from, so redeploy arms and kit after a `core/` change. It then pushes `tool-lab-<version>.zip`: the release `lab` as `lab-bin`, the `tool-lab` wrapper as `lab` and `dataset/manifest.json`, from which the installer fetches and verifies the photos.
- On the MacBook "Start owner run.command" runs `lab-owner-run <c>` and opens the landing page in `~/BasaltLab/owner/<c>/`. The script runs under `/bin/bash` 3.2.
- A run takes hours, so it is started for a night. A second start of the same campaign keeps finished runs (`labdrive campaign --resume`), refuses another core and takes no arm that the first start did not measure; an arm that loses ten runs in a row is cut out and the others go on; the pages are written before the first run.
- A night needs no administrator right: labdrive reads each arm's signposts from the file the arm writes (`LAB_SIGNPOSTS`), not from the live log stream. A `snap` for a frame the campaign missed needs none either.
- A newly built driver's first capture can raise macOS's screen recording confirmation, which rejects every run until someone answers it: after `make deploy-kit`, have one run made with the owner present.
- `lab-owner-run --check` prints power, grants, display, gates, core and disk and changes nothing; run it over ssh before a night. A second display (HDMI dummy) fails it; a VM or app that costs CPU fails `gates` by name. Herdr and Ardia are closed by the owner before the start. The load gate's always-on processes go in the MacBook's `~/.config/basalt-native-lab/gate-baseline` (harness/sampler/AGENTS.md), never in git.
- Hello twins are measured, never rated, walked by VoiceOver or snapped.
- The VoiceOver page lists the Mac arms measured there and every iPhone arm of the kit (`voiceover` in `campaign.js`).
- The pages are classic scripts without a build, because they open from `file://`; their logic hangs on `globalThis` so that `bun test ./harness/owner/tests` (in `check-fast`) can load it.
- `make rating-set CAMPAIGN=c` reads `results/c/frames/{mac,phone}`. The key `results/c/rating/rating-key.json` never leaves the dev host, and the set names no arm.
- `make collect-owner CAMPAIGN=c [DRY=1]` replaces `results/c/owner` and packs.
