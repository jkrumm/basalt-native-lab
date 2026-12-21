# Spike: delivery to the MacBook

Row nl-spike-delivery, run 2026-12-21. Question: can the dev host put a Developer ID signed Mac build on the MacBook with no human per push, and what does notarization cost? Code: `spikes/delivery/`, `mk/delivery.mk`, `scripts/doctor.d/delivery.sh`.

## Result

The row of the result table that came true: quarantine absent, no prompt, watcher ok. `nl-deliver-macbook` ships this watcher as its LaunchAgent; `nl-deliver-mac` pushes with `macbook-file put` and notarizes only at campaign tags.

```
quarantine=absent
prompt=none
watcher=ok
notarize_s=26
```

```
verb uname -a=accepted
verb launchctl list=accepted
verb xattr -l=accepted
verb open -a=accepted
verb ls=accepted
```

## What was run

| Step | What | Outcome |
|-|-|-|
| 1 | `build.sh 0.0.1` under the Apple slot: swiftc, Developer ID sign with the hardened runtime and a secure timestamp, `ditto -c -k --keepParent` | 16 KB zip, `codesign --verify --deep --strict` clean |
| 2 | `macbook-file put` of the zip, `watch.sh`, `install.sh`, the plist template and a SHA256SUMS file into `~/Inbox/mini/basalt-lab`; one ask-human request whose command hash-checks and runs `install.sh` | owner approved the one dialog about 100 s after the request; the zip was unpacked into `~/Applications/Basalt Lab/` and the LaunchAgent loaded |
| 3 | over ssh: `xattr -lr`, `open`, `pgrep` 5 s later | no `com.apple.quarantine` on any file; the app ran with no dialog and no click |
| 4 | `build.sh 0.0.2`, `macbook-file put` of the second zip | the watcher installed 0.0.2 within seconds, nobody involved; `defaults read` showed 0.0.2 |
| 5 | notarize 0.0.1 | see below |
| 6 | five commands over ssh | all five ran with their normal exit code |
| 7 | `macbook-file put` of an empty file named `REMOVE` | the watcher removed the app, the agent, itself and the inbox folder; `ls ~/Applications/Basalt\ Lab | wc -l` prints 0 |

## Findings later rows rely on

- **Quarantine.** Files that arrive by `macbook-file put` (tar over ssh) and are unpacked by `ditto -x -k` carry only `com.apple.provenance`, which is not a quarantine flag and never prompted.
- **Not notarized runs.** Version 0.0.2 was never notarized: `spctl --assess` says `rejected, Unnotarized Developer ID`, yet `open` starts it and it stays running. `spctl` is the wrong proof of "will start" for a pushed build; `pgrep` after `open` is the right one. Version 0.0.1 assessed as `Notarized Developer ID` because its zip was submitted (the ticket is looked up online; nothing was stapled).
- **Watcher.** `WatchPaths` on the inbox folder fired on each `put`. The script waits for the zip size to hold for 2 s and for `unzip -t` to pass (a put streams a tar), verifies the signature, quits a running copy and reopens it after the swap. A put never replaces an existing file, so every push needs a new zip name (`hello-<version>.zip`); the watcher deletes a zip once installed.
- **The app was not running at the second push** (it had exited by then), so the quit-and-reopen branch is unexercised.
- **The dialog.** The factory refuses an ask-human request for a command that needs no secret or physical act. This one passed because its text says it needs the owner's yes. The dialog shows only the command, so the command carries the hash check and the mission says what the agent does.
- **ssh verbs.** The MacBook's forced command runs any command that is not a known verb in the login shell: the five commands ran as given, none refused (126 would be a known verb with arguments it does not take).

## Notarization time

One submission (0.0.1, 16 KB), Developer ID, hardened runtime. `notarytool submit` without `--wait` inside the Apple slot, the slot released, `notarytool info` polled every 20 s outside it.

| Measure | Seconds |
|-|-|
| upload (the submit command) | 1 |
| queue to verdict, as the poll saw it | 25 |
| submit start to `Accepted` (`notarize_s`) | 26 |

One sample of a tiny bundle; a real arm bundle (a CEF framework, a Rune binary) uploads more bytes and a first submission of a new bundle id may queue longer. The 2400 s threshold of the result table is far away, so the campaign step keeps notarizing in the foreground of its own step, not in the background.

## The Apple slot is the slow part

The second build waited 1738 s for a test slot: the slot is one at a time across repos, and sibling Apple jobs queued ahead of it. Notarization itself took 26 s. A push that needs a build is gated by the slot, not by Apple; only upload and polling stay outside it.

## Cleanup

After step 7 the MacBook holds no Basalt Lab files, no LaunchAgent and no watcher log. The signing identity and notary key were read through `secrets-run`; none is in a file or log. `MACBOOK_SSH` (the MacBook's ssh alias) is read from the environment, by `scripts/doctor.d/delivery.sh`.
