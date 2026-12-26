# Living with each stack

The evidence, item by item with grade and link, is in [results/evaluation/upkeep.json](../results/evaluation/upkeep.json); the questions and rules are dimensions 5, 7 and 8 of [spec/evaluation.md](../spec/evaluation.md). Read 2026-12-26.

## Verdicts

Upkeep and code quality do not separate the stacks much yet. All five frameworks went green on a newer version without a source change. The verdicts are the same across stacks; what differs is upstream maturity and what CI can check.

- **CI and delivery:** "usable" for all six (Rune, SwiftUI + AppKit, Tauri CEF, Tauri wry, Native Shell, Expo).
- **Code patterns and maintainability:** "weak" for all six. The rule in spec/evaluation.md, written before the data, is "workarounds in most screens", and it fires for every stack. The two counts beside the verdict below split those entries into gaps (code that exists only because something cannot be done or breaks) and rules (things a developer has to know). Gaps run from 7 to 12: Expo has the most, then SwiftUI and Tauri CEF with 10. The entries come from one code reading per stack and the split is a judgment, so a spread this small does not rank them.
- **Upkeep and risk:** "usable" for all six. None reaches "strong": each misses on upstream response, on stable releases, or on an item nobody has answered yet. The differences are in the items, not in the verdict.

## What the trial bumps showed

Each figure is one run; the hosts differ, so the minutes do not compare across stacks.

- **SwiftUI:** Xcode 27.3 instead of 27.1, 32 min on a hosted Mac.
- **Rune:** 590 commits forward, 15 min on the dev host at load about 38.
- **Native Shell:** 0.11.1, 40 min on the dev host at load about 30, queueing included.
- **Expo:** SDK 59 with React Native 0.89.1, 29 min on the dev host at load about 30. No source change, but the pinned install exclude list had to go, worklets moved back from 0.14.2 to 0.14.1, and `expo install --fix` could not write three plugin entries into the app config.
- **Tauri:** v3 branch head (no newer release), 23.5 min on the shared, loaded dev host.

"Green" means the stack's checks and builds passed. It does not mean the app was looked at or measured.

## What separates the stacks

- **CI coverage:** Native Shell runs its check, headless UI tests included, on Linux; its packaging and Mac lints still need a hosted Mac. Tauri's hosted CI never builds the CEF or wry app.
- **Failed board write:** Rune shows nothing, Expo does not catch it, and the others show a message. Rune and Expo are not fixed now: both go to the fault test (factory Issue 11962), and fixing them first would bend that test.
- **Maturity:** Rune has no releases and is pinned to a revision. Tauri 3 is an alpha. Native Shell is 0.x and two months old.
- **Hosted Mac runs:** some never got a runner, for Swift (19 of 52) and Tauri (16 of 49).

## What the record cannot tell

The stacks were started on different days and by different leads, so counts of fix commits, review findings and stalls are shown and never ranked.

The second change exercise (C2) and the five planted faults have not been run.

## Numbers

| Stack | CI and delivery | Code and maintainability | CM3 gaps / rules | Upkeep and risk | Bump | Minutes (one run; hosts differ) | Fixes after done | Review findings (important) | Hosted run minutes |
|-|-|-|-|-|-|-|-|-|-|
| Rune | usable | weak | 7 / 3 | usable | [fe9b5cf (dev, 590 commits)](https://github.com/jkrumm/basalt-native-lab/commit/9222fd487e5fc81347a3e52112f6622cbc8737d3) | 15.3 | 7 | 15 | 242 |
| SwiftUI + AppKit | usable | weak | 10 / 2 | usable | [Xcode 27.3](https://github.com/jkrumm/basalt-native-lab/commit/e47a13a6ff59be0a27fad317cf5ed513140aa90c) | 32 | 10 | 29 | 1698 |
| Tauri CEF | usable | weak | 10 / 0 | usable | [v3 branch cb14e64](https://github.com/jkrumm/basalt-native-lab/commit/a27fe183861930531ab89bca850b69bd7f204cf8) | 23.5 | 12 | 23 | 1000 |
| Tauri wry | usable | weak | 8 / 1 | usable | [v3 branch cb14e64](https://github.com/jkrumm/basalt-native-lab/commit/a27fe183861930531ab89bca850b69bd7f204cf8) | 23.5 | 12 | 23 | 1000 |
| Native Shell | usable | weak | 8 / 2 | usable | [0.11.1](https://github.com/jkrumm/basalt-native-lab/commit/b9763d03473b20eefdd9151ed46f163f7313eefd) | 40.1 | 0 (screens only finished 2026-12-26) | 12 | 1158 |
| Expo | usable | weak | 12 / 1 | usable | [SDK 59.0.7, React Native 0.89.1](https://github.com/jkrumm/basalt-native-lab/commit/ae699011e89a472fad7da1ac70b56cbcb356b068) | 29 | 4 | 7 | 601 |

Tauri CEF and wry share the bump run, fix commits, findings and hosted minutes: one directory and one workflow.
