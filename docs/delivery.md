# Delivery

Read before a deploy, a `make verify` or `make version`, or a change to `mk/deliver.mk` or the delivery scripts.

Deploy and the outbox job copy a differing `dataset/manifest.json` to the MacBook. `make deploy [ARMS=ids]` builds, Developer ID signs and pushes every Mac arm whose version (0.1.N, N = commits touching the first path segment of the arm directory (`arms/tauri` for both Tauri arms),
`core`, `tokens`) differs from the MacBook's `installed.json`; `make arm-release ARM=id` is its build door (the arm's
`make -C arms/<dir> release ARM=id` in the Apple slot, then the version and `LabSha` stamped, never committed).
`make notarize TAG=campaign-<n>` notarizes, staples and pushes the arms and writes `results/<tag>/notarize.json`;
A built zip waits in the outbox
(`$XDG_STATE_HOME/basalt-lab/outbox`, the newest version per arm) until the MacBook takes it: an away MacBook leaves the
deploy pending with exit 0 (a refused ssh login is not away: deploy, flush and verify fail), and the `com.jkrumm.basalt-native-lab-outbox` job (`make outbox-setup`, every 600 s, from the
main checkout) pushes it later. Never raise an Errand to wake the MacBook.

While someone compares the apps on the MacBook (a campaign's, before sign-off), set the hold:
`make mac-hold REASON="campaign-1 is being compared"`, and lift it with `make mac-release`. It is one file per host
(`$XDG_STATE_HOME/basalt-lab/mac-hold`), so it binds every checkout and the outbox job; a checkout from before the hold
existed ignores it. Under it `make deploy`, `make notarize` and `make outbox-flush` still build and stage, push no Mac app,
print the reason and exit 0; the arms count as pending. Tool and rating zips, the dataset manifest and the iPhone install
are not held. Nothing on the MacBook is restored.

`make verify` prints what the MacBook holds and
fails on an arm that is neither installed nor pending; an arm a running deploy builds or pushes at that version is pending, a deploy that died is not. `make version` is that LabSha, or HEAD of the last green
`make deploy` without `ARMS` when no Mac arm changed in between, so an iPhone-only commit counts as deployed. A run with `ARMS` records HEAD per arm it named
(`$XDG_STATE_HOME/basalt-lab/arms/<id>`), not as a whole. The factory's ship gate and Watch name their commits in `FACTORY_COMMITS`;
`make version` answers with the newest of them when every arm each one changes was deployed from it or later, so a lead ships after
`ARMS` naming those arms. Arms of one directory change together: a change under `arms/nitro` needs `ARMS=nitro-ios,nitro-ios-hello`. `make deploy` then installs each changed iPhone arm
(`platform = "ios"` in `arms/<dir>/arm-ios.toml`) on the paired iPhone with devicectl, development signed: the Mac part decides the
exit code, `make arm-device ARM=id` is the iPhone build door (the arm's `make -C arms/<dir> device`, run outside the Apple slot: the
recipe takes it for signing, so a compile it runs as `apple-slot --build` holds no Apple slot; the version and LabSha
stamped by the build), and a phone that is away is skipped and recorded in `$XDG_STATE_HOME/basalt-lab/deploy-ios.jsonl`
(`LAB_DEVICE=none` forces that path). An installed line holds the build's `labsha`, which the phone lane compares with the
campaign's; an arm the phone holds at the current version without such a line is installed again; `make verify` ends with the phone's table, "iphone: unreachable (pending)" when it is away.
The MacBook's alias is `MACBOOK_SSH` (env or
`~/.config/basalt-native-lab/env`). An arm's name in a zip and in `installed.json` is its id with `-` as `_` (the installer
cuts a zip name at the first dash). Scripts: `scripts/arms.sh`, `deploy.sh`, `mac-deploy.sh`, `lab-outbox.sh`, `outbox-setup.sh`, `ios-deploy.sh`, `mac-sign.sh`, `mac-notarize.sh`,
`lab-verify.sh`, `verify-signature.sh`, `apple-credentials.sh`; targets in `mk/deliver.mk`.
