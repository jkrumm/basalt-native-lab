# Spike: Expo Exact (exact)

Plan row `ex-hello`. One pinned commit, a hello in Contract on the Mac and the iPhone simulator, `lab-core` behind it, and what Exact can do per SPEC item. Written 2027-01-01 on the dev host, which was loaded. This adds no arm.

**Outcome:** the row "both start and show the photo count". The Mac app and the simulator app each show 10000 photos from `lab-core`.

## Pin

| What | Value |
|-|-|
| Exact | `expo/exact`, commit `96889a9cded0507052f69af4156e39f217406ba0` |
| Pinned in | `arms/exact/pin.toml` (commit, Rust) |
| Install | `scripts/exact.sh`: a checkout and its CLI under `~/BasaltLab/exact/<commit>`, nothing on PATH, another commit refused |
| Toolchain | Rust 1.100.1 (Exact's own, not the repo's), Bun 1.5.0 from the host (Exact names 1.4.5; its frozen lockfile installed), Xcode 27.1 |

Exact builds apps from the checkout's sources, so the checkout is part of the pin.

## What ran

| Step | Result |
|-|-|
| CLI build (`cargo install --locked`) | 24 min at a host load near 60 |
| `exact setup` | web, iOS and macOS ready (local Xcode) |
| `exact check` (app, macOS, iOS) | pass, one warning (`lower-count-plural` on "photos") |
| Mac hello (`make exact-mac`, unsigned) | built and launched: "10000 photos", the button counts, 36 of 10000 rows mounted |
| iPhone hello, simulator (`exact dev ios`) | installed and launched on an iPhone 17 simulator: 10000 photos, Liquid Glass, the four swatches, the rows |
| Headless test (`make exact-test`) | 1 passed; the test answers the module |
| iPhone device | not tried |

`exact build ios --sdk simulator` refuses a source checkout (`build.stamp-refused`, it wants a host pack), so `make exact-ios` runs `exact dev ios --once`. A standalone simulator app is built from the checkout (`cargo run -p exact-apple-tool -- build simulator`); that was not tried.

## lab-core bridge

A direct Rust link. `arms/exact/hello/modules/lab` is an Exact module: `module.contract` declares `read info() -> Info`, and `rust/lib.rs` implements the generated `Operations` trait over `lab-core` by path, without `http`. Contract reads it as a resource. It links on macOS and the iPhone simulator. Nothing under `core/` changed, and `core/ffi` is not used (`modules/AUTHORING.md`, "Write a provider in Rust").

Two limits shape the bridge:

- A provider crate may not read a file outside the local crates at build time, so neither the dataset manifest nor `core/theme` (which includes `tokens/out/themes.json`) can be compiled in. The manifest is read at run time from beside the dataset's images. The four colours are a copy in `arms/exact/hello/tokens.json`, which `make exact-tokens` compares with the token set.
- A value crosses the bridge as a declared Contract type. Every core call an arm needs is one operation in `module.contract`.

A simulator app's `HOME` is its container, so the provider takes the host's lab home from `SIMULATOR_HOST_HOME`. An iPhone device needs the dataset in the app, which is not solved here.

## Views and accessibility

Printed by a library injected into the unsigned Mac app, which walks the window's views and the app's own NSAccessibility tree. No external accessibility client and no `labdrive` run: the console had system dialogs up.

Mac view classes, each a real AppKit view: `ExactHost.ExactWindow`; `NSSplitView` with `ExactHost.MacSidebarPage` and `ExactHost.SessionView`; `ExactHost.SceneBoxView` (boxes), `ExactHost.SceneTextView` (text), `ExactHost.AppSceneControl` around `ExactHost.MacButtonFace`; `MacMaterialView` over `NSGlassEffectView`; `ExactHost.SceneScrollView` with `ExactHost.RangeClipView` and `ExactHost.FlippedDocumentView`.

```
AXWindow "Lab Hello"
  AXSplitGroup
    AXStaticText id=photos "10000 photos"
    AXButton id=count "Count 0"
    AXStaticText "Glass surface"
    AXScrollArea id=rows
      AXStaticText id=row-1 ...
```

`testId` is the accessibility identifier, so a driver can find the views.

## Theme

Colours are ordinary values in Contract. The hello reads `tokens.json` with `data tokens: Tokens from "./tokens.json"`, which is compiled in. It has the light set only. Four token sets, switched while the app runs, are the arm's work.

## Testability

| Need | What Exact has |
|-|-|
| Headless run | `exact test`: the engine without a host; ran here, 79 ms |
| Host test | `exact test ios` refuses an app with a Rust provider (`verify.incomplete`: the prebuilt development host cannot load it) |
| Scripted input | Mac dev builds take `--exact-script 'wait-for:id:ms;press:id'`; ran |
| Screenshot | `--exact-snapshot-png` and `--exact-probe` (a JSON report with view counts and texts); ran |
| Control socket | `--exact-control-socket`, dev builds only; `exact inspect` and `show` need `exact dev macos`; `show ios` and `press ios` cannot reach an app with a Rust provider |
| Launch arguments | environment variables reach the provider (`LAB_DATASET_DIR`); the host's flags are `--exact-*`; the iOS app declares a URL scheme |
| Signposts | none found; `core/ffi/c/signpost.c` through the provider is untried |
| Frame timing | `exact record ios --frames` is read, not run; `labdrive` was not run |
| Hot reload | `exact dev ios`: a saved edit of `app.contract` was on the simulator within 45 s (not timed more closely). With a Rust provider each save links the Swift modules again. The Mac relaunches on save (read) |
| Signing | Mac and iOS build `--unsigned`; `--sign-identity` with `--provisioning-profile` for a signed build (`platforms/macos.md`, `platforms/ios.md`); read, not run |

`exact dev ios` did not stop on SIGINT here; SIGTERM stopped it.

## Build and size

One run each on a loaded host; none is a lab figure.

| What | Value |
|-|-|
| Mac development build, first | 405 s (engine 284 s, Swift 87 s), after earlier failed runs had compiled most dependencies |
| Mac release build, warm caches | 275 s |
| iPhone simulator development build, first | 1088 s |
| Mac `.app`, development | 57176 KiB, no manifest |
| Mac `.app`, release | 7916 KiB, no manifest; not launched |
| iPhone simulator `.app`, development | 49660 KiB, no manifest |

## Per SPEC item

One line per item. `can`: Exact has an attribute or component for it. `own-drawn`: a system control exists, Exact offers only a drawn one or app code. `own native`: needs an own Swift view or access hatch. `not possible`: Exact cannot. `[ran]`: exercised here. `[read]`: found in the docs at the pin, not run. Pages are under `docs/site/pages/` of the pin unless they start with another folder. No item came out `own native` or `not possible`.

SH1 can (Mac, iPhone) [read]. Sidebar: `split` route with `listStyle="sidebar"`. iPhone: a tab row with names and icons becomes a `UITabBarController`. `navigation.md`.
SH2 can (Mac, iPhone) [read]. A route's `header` is the window toolbar or navigation bar, with `input type="search"` in it; the scheme toggle is a button calling `setScheme`. `navigation.md`, `forma.md`.
SH3 can (Mac) [read]. A button with `-exact-menu="status"` is the status item, its popover the menu; the counts are its label. Not on the iPhone. `platforms/macos.md`, `interactions.md`.
SH4 can (Mac) [read]. `-exact-menu` puts a button in the menu bar, `aria-keyshortcuts` gives it the shortcut. `platforms/macos.md`.
SH5 can (iPhone) [read]. A `modal` route with `detents="medium,large"`; the Mac presents the route as a sheet. `navigation.md`.
SH6 can [read]. `-exact-spring(stiffness, damping, mass)`; 0.35 s and 0.85 convert to about 322, 30.5 and 1. `motion.md`.
SH7 can (Mac, iPhone) [read]. `sharedElement` with `-exact-layout-transition`, grid and viewer in the two arms of an `if`. `motion.md`.
SH8 can [ran a surface; bars read]. `backgroundMaterial="glass"` mounts `NSGlassEffectView` or Liquid Glass; system bars bring their own. `styles.md`.
P1 own-drawn [ran a list; grid read]. A virtualized `list` takes rows only (no `@grid`), so the app builds rows of cells and computes the columns from the width. `contract-grammar.md`.
P2 can [read]. `-exact-max-zoom` on a `scroll`: pinch, double tap or double-click; the limit for 1:1 is computed by the app. `interactions.md`.
P3 can [read]. A horizontal virtualized `list` with `scrollIntoView(list, key)` and `firstVisibleKey`; scrub and follow are app code. `contract-grammar.md`.
P4 can [read]. `aria-keyshortcuts` and `keydown` on the Mac, paging scroll or swipe gestures on the iPhone. `interactions.md`.
P5 own-drawn [read]. A list selects several rows, grid cells do not: the app keeps the selection from `shiftKey` and `metaKey`, or from a select mode. `contract-grammar.md`.
P6 can [read]. An `inspector` route, or app layout. `contract.md`.
B1 can [read]. One virtualized `list` per column. `interactions.md`.
B2 own-drawn [read]. `reorderdrop` moves within one list (macOS asks to leave `reorderGroup` unset); between columns it is `draggable` links with `dropAccept` on Mac and iPhone; the keyboard move is app code. `interactions.md`.
B3 can [read]. `input` is the platform's text field, with composition events. Kana to kanji not tried. `controls.md`.
B4 own-drawn (Mac), can (iPhone) [read]. A `dialog` with an `input` and an app-filtered list; on the iPhone a `modal` route with a search field. `accessibility.md`, `navigation.md`.
B5 can [read]. `contextPopover` opens the system's context menu. `interactions.md`.
B6 can [read]. The undo is the core's; buttons with `Mod+Z` give the menu item and Shake to Undo. `interactions.md`, `platforms/macos.md`.
B7 can [ran a read; no write]. Operations on the Rust provider. `modules/AUTHORING.md`.
R1 can [read]. One `text markup="markdown"` per block in a virtualized `list`: headings, lists, quotes, code blocks. `contract/reference/docs/recipes/long-text.md`.
R2 own-drawn [read]. No highlighter found: the app tokenizes and colours the runs. `styles.md`.
R3 own-drawn [read]. `svg` paths and pointer events; no chart component. `contract-grammar.md`.
R4 can (Mac, iPhone) [read]. `user-select="text"` on a column or row selects across its paragraphs; on the Mac on a `list` too, off-screen rows included. `interactions.md`.
R5 own-drawn [read]. The system Find bar serves only an `iframe` or a `textarea -exact-find=true`; over native text the app has the field and `decorations`. `controls.md`, `contract-grammar.md`.
R6 can [read]. The app lists the headings and calls `scrollIntoView(list, key)`. `contract-grammar.md`.
T1 can [read]. `setScheme` with `light`, `dark` or `system`. `forma.md`.
T2 can [read]. `exactMedia` reports `prefersContrast`. `accessibility.md`.
T3 can [read]. Colours bound to state, `AccentColor` for the system's. `styles.md`.
T4 can [read]. `backgroundMaterial="glass"` or a solid colour; `prefersReducedTransparency` is reported. `styles.md`, `accessibility.md`.
T5 own-drawn [read]. App state over its own sizes, or a Forma mode axis. `forma.md`.
T6 can [read]. App layout over the tokens. `styles.md`.

## For rows after this one

- **The pin is a commit.** A move of it can change the language; read `docs/site/pages` there first.
- **Not the repo's Rust.** Exact brings 1.100.1, so the arm compiles `lab-core` with another compiler than the other arms. `docs/PROTOCOL.md` section 3 has to say whether that is acceptable.
- **Build cost.** A cold machine spends most of an hour on the CLI and the first two hosts. No `make check` tier builds the hello.
- **The driver.** `testId` reaches accessibility on the Mac. An outside client and `labdrive` are untried.
- **Upstream candidates, not filed:** `exact dev ios` ignoring SIGINT, no `exact test ios` with a Rust provider.
