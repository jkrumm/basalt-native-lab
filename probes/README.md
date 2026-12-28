# Probes

Small apps that try one system or rendering item per stack, outside the arms, so no arm's size, lines or speed moves.
The answers they back are in `results/evaluation/possible.json`; `report/possible.md` reads them.

Each `<stack>/<item>/` holds the item's code and its proof (`proof*.txt`, `proof*.png`). Fixtures are in `fixtures/`.
Run from the repo root, inside the Apple slot:

| Stack | Command | Needs |
|-|-|-|
| Swift | `scripts/apple-slot probes/swift/run.sh [item...]` | the Mac |
| Rune | `scripts/apple-slot probes/rune/run.sh [item...]` | the Mac |
| Tauri | `scripts/apple-slot probes/tauri/run.sh <wry\|cef> [item...]` | the Mac |
| Native Shell | `scripts/apple-slot --sim probes/nsh/run.sh <mac\|sim> [item...]` | the Mac or an iPhone simulator |
| Expo | `scripts/apple-slot --sim probes/expo/run.sh [item...]` | an iPhone 17 simulator |

The proofs were taken on a Mac with a locked console: nothing that needs a window on screen was seen there. The
exception is the CEF video proof (`tauri/video/proof-cef.*`), taken on 2026-12-28 with the console unlocked. Delete a
probe's build folders after use; they are large and untracked.
