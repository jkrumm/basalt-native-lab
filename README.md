# Basalt Native Lab

One app, built in six stacks and compared: Rune, SwiftUI, Tauri 3, Native Shell, Expo and NitroUI. The app, Basalt Lab, shows 10,000 photos, a board with 800 cards, a long document and a live theme. Every version shares one Rust core and one set of design tokens, so what differs is the stack.

The lab ran from 21 to 30 December 2026. **[Read the paper](report/paper.md)** for the results, the method and its limits.

![Ratings from 1 to 5 for eight steps in the Mac apps, by one user in one sitting. All lie between 3 and 5.](report/figures/ratings.svg)

## The answer

1. All Mac apps were good to use. One experienced user rated every step between 3 and 5.
2. **SwiftUI + AppKit** for apps that stay on Apple devices and live from system features.
3. **Tauri 3 on Apple's web view (wry)** for a web product that also needs a desktop app.
4. **Tauri 3 on CEF** only when you need Chromium itself: 347 MiB on disk, about 400 MiB idle.
5. **Rune** for one drawn interface that looks and moves the same on every system.
6. **Native Shell** for small tools on several systems, written in TypeScript.
7. **Expo** or **NitroUI** for a React team on the iPhone. This is provisional: the iPhone apps have not been compared by hand yet.
8. The largest measured gap, stutter in Tauri wry, was made of single late frames, and the user did not feel it.
9. Nothing in the repo noticed 22 of 59 planted faults. Lost keyboard focus and two edits at once slipped through in every stack.
10. iPhone speed was not measured, and Windows and Linux were not run.

## The arms

An arm is the app on one stack. Pinned versions are in the paper.

| Stack | Mac | iPhone | Folder |
|-|-|-|-|
| Rune | yes | yes | [arms/rune](arms/rune) |
| SwiftUI + AppKit | yes | yes | [arms/swift](arms/swift) |
| Tauri 3 on wry (WKWebView) | yes | trial build | [arms/tauri](arms/tauri), [wry](arms/tauri/wry), [ios](arms/tauri/ios) |
| Tauri 3 on CEF (Chromium) | yes | no | [arms/tauri](arms/tauri), [cef](arms/tauri/cef) |
| Native Shell | yes | yes | [arms/nsh](arms/nsh) |
| Expo | no | yes | [arms/expo](arms/expo) |
| NitroUI | no | yes | [arms/nitro](arms/nitro) |

## Run it

You need a Mac with Xcode. `make doctor` lists what is missing. The photos take about 3 GB.

| To do | Command |
|-|-|
| Fetch the photos | `make dataset-fetch` |
| Test the core | `make core-test` |
| Build a Mac app | `make swift-build-mac`, `make rune-build`, `make tauri-build ARM=wry` or `ARM=cef`, `make nsh-package` |
| Build for the iPhone simulator | `make swift-build-phone`, `make rune-ios-build`, `make expo-build`, `make nitro-build` |
| Redraw the paper's charts | `python3 report/figures/make.py` |

Installing on a phone and signing need your own Apple account; see [docs/delivery.md](docs/delivery.md).

## Find your way

- [report/](report/README.md): the paper and the chapters behind it
- [docs/SPEC.md](docs/SPEC.md): what every arm builds
- [docs/PROTOCOL.md](docs/PROTOCOL.md): how anything is measured
- [spec/PARITY.md](spec/PARITY.md): what each arm built, drew itself or could not do
- [results/](results): the records behind the figures

If you are a coding agent, read [AGENTS.md](AGENTS.md) first, then the `AGENTS.md` of the arm you change.

## Licence and data

The code is under [Apache-2.0](LICENSE). The photos are 10,000 images from Open Images, each CC BY 2.0. They are downloaded and not stored here; [dataset/ATTRIBUTION.md](dataset/ATTRIBUTION.md) credits every author. The long document is The Rust Programming Language, under MIT or Apache-2.0.
