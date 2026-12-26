# Spike: Native Shell (nsh)

Plan row `nl-spike-nsh`. One pinned release, a hello on the Mac and the iPhone in TSX, `lab-core` behind it, and what nsh can do per SPEC item. Written 2026-12-24 on the dev host (load 16 to 80, console locked). This adds no arm.

**Outcome:** the row "Mac and iPhone hello run, `lab-core` reached on both, AX tree names the button and a row". The iPhone hello is installed on the paired iPhone and ran there.

## Pin

| What | Value |
|-|-|
| nsh | `v0.11.0`, commit `02c8f4fbae450c705340178e1ce34e49a44961c8` (released 2026-12-23, Apache-2.0) |
| Pinned in | `arms/nsh/pin.toml` (version and the archive's sha256); `nsh-core = "=0.11.0"` in the hello's crate |
| Install | `scripts/nsh.sh`: per user under `~/BasaltLab/nsh/v0.11.0`, `NSH_HOME` beside it, nothing on PATH or in `~/.nsh` |
| Toolchain | Rust 1.99.1 (the repo's pin), Xcode 27.1 |

## What ran

| Step | Result |
|-|-|
| Rust test and headless UI tests (`make nsh-test`) | 7 passed: the core counts 10000, the button counts, under 100 of 10000 rows exist, the four token sets are picked |
| `nsh check` | no type errors |
| Mac hello (`make nsh-mac`) | packaged, Developer ID signed, `verify-signature` ok, launched: "Hello from nsh: 10000 photos" |
| iPhone hello, simulator | ran on the iPhone 17 simulator: 10000 photos, UIKit views, glass visible |
| iPhone hello, device (`make nsh-device`) | development signed, installed as `com.jkrumm.basaltlab.nsh.hello`, launched: 10000 photos, UIKit views, `UIVisualEffectView`, `lab.ready` posted |

## lab-core bridge

A direct Rust link. TSX imports `lab-nsh`, an nshm in `arms/nsh/ext/lab-nsh` (under `hello/` at the spike, whose hello and `make nsh-mac`, `nsh-ios` and `nsh-device` the arm has replaced; `arms/nsh/hello` is gone, and the hello twin of `docs/PROTOCOL.md` is `arms/nsh/twin`) that depends on `core/lab-core` by path, so it is the lab's core at the same commit. `core/ffi` is not used.

It needed one change to the core. `lab-core` pinned `ureq =3.6.0` for `lab dataset fetch`, and nsh 0.11.0 requires `ureq ~3.5.2`, so Cargo found no version. The fetch is now behind the feature `http`, on by default; only nsh turns it off.

The hello embeds `dataset/manifest.json` (5.1 MiB) and seeds from those bytes. An arm would read the dataset directory as the others do.

## Views and accessibility

Printed by the hello itself after the first frames (`Lab.viewDump()`): a walk of `NSWindow.contentView` and of the app's own NSAccessibility tree. `labdrive` was not run: it needs an unlocked console.

Mac view classes: `NSView`, `NshView`, `NshContainer`, `NshGlassBackdrop`, `NSGlassEffectView` with AppKit's content holder and hosting views. These are AppKit views, one per element, not one drawn surface.

iPhone view classes (device and simulator): `RootView`, `NshView`, `TextView`, `NshScrollView : UIScrollView`, `UIVisualEffectView`.

AX labels found on the Mac:

```
AXWindow
  AXStaticText Hello from nsh: 10000 photos
  AXStaticText Theme dark
  AXButton Count up
  AXButton Row 1
  AXButton Row 2
  AXButton Row 3
```

## Theme

nsh's theme input is shadcn/ui's `cssVars` (in `nsh.json` `"theme"`, or `setTheme()` at run time), not CSS. The Tailwind classes name those tokens. The hello imports `tokens/out/themes.json`, maps eight roles to shadcn names and calls `setTheme` (today `arms/nsh/app/theme.ts`).

Light and dark follow the system by themselves. nsh reports no increased contrast, so the nshm reads it from `NSWorkspace` or UIKit and the hello asks once a second. The headless tests stand in `Lab.increasedContrast`; the system setting itself was not switched.

## Testability

| Need | What nsh has |
|-|-|
| Headless run | `nsh test`: the real engine without a window; ran here |
| View tree | `--trace` (native view operations), `app.layout()`, `app.accessibility()`; read, not run |
| Screenshot | `app.screenshot()` needs a real platform window (`nsh test --target macos`); read, not run |
| Scripted input | `press`, `type`, `scroll` in `nsh test`; ran (`press`) |
| Signposts | none in nsh. The nshm compiles `core/ffi/c/signpost.c`; both calls run headless, in the simulator and on the iPhone |
| Frame timing (`labdrive`) | not run. With the console locked no display frame arrived on the Mac, so `requestAnimationFrame` never fired and `lab.ready` was not posted there |

## Build, size, memory

One run each on a loaded host; none is a lab figure.

| What | Value |
|-|-|
| Mac release runner | 4 min 9 s |
| iPhone device release runner | 9 min 5 s |
| iPhone simulator release runner | 4 min 16 s |
| First `nsh test` (the crate, then the headless runner) | 5 min 38 s, 3 min 55 s |
| Mac `.app` | 26208 KiB, manifest included |
| iPhone `.app` | 25244 KiB, manifest included |
| Mac footprint at rest, console locked | 28 MB and 37 MB in two runs |

## Per SPEC item

One line per item. `can`: nsh has an API or component, native-backed or not. `own-drawn`: a system control exists, nsh offers only a drawn one or app code. `not possible`: nsh cannot. `[ran]`: exercised here. `[read]`: found in the docs or source at the pin, not run. No item is `not possible`, and none had two failed tries.

SH1 own-drawn (Mac), can (iPhone) [read]. Mac: `SplitView` draws resizable columns, no NSSplitViewController source list. iPhone: the system tab bar of `nsh/mobile` is a `UITabBar`.
SH2 own-drawn (Mac), can (iPhone) [read]. Mac: `TitleBar`, `Toolbar` and `Input` drawn by the app, no NSToolbar items or NSSearchField. iPhone: `NavStack`/`NavPage` with the system header; the search field is app code.
SH3 can (Mac) [read]. `Tray.set` from `nsh/desktop`, an `NSStatusItem` with an NSMenu.
SH4 can (Mac) [read]. `Menu.setApplicationMenu` with `shortcut` per item, plus `keymap`.
SH5 own-drawn (iPhone) [read]. `Sheet` with `detents` is drawn by nsh. The system sheet is `Dialog presentation="pageSheet"`, without the app's detents.
SH6 can [read]. Springs take stiffness, damping and mass; 0.35 s and 0.85 convert to about 322 and 30.5.
SH7 can [read]. `sharedElement` and `sharedBounds` with `sharedTransition`. Used from a grid cell by the arm: seen headless under `nsh test --trace`, not yet on a screen.
SH8 can [ran]. `glassEffect` mounts `NSGlassEffectView` on macOS 26 and `UIVisualEffectView` on the iPhone, per element.
P1 can [ran a list; grid read]. `List` mounted only the near rows of 10000; `numColumns` makes the grid, the count computed from the width by the app.
P2 can [read]. `Scroll` with `maximumZoomScale` and `zoomTo`; double press is app code.
P3 can [read]. A `horizontal` `List` with `scrollToIndex`; scrub and follow are app code.
P4 can [read]. `keymap` arrows on the Mac, a paging `List` on the iPhone.
P5 can [read]. Press events carry `modifiers`; the selection is app state.
P6 can [read]. App layout with `Link`.
B1 can [read]. One `List` per column.
B2 can [read]. `dragValue`, `canDrop`, `onDrop` between any views; the keyboard move is app code.
B3 can [read]. `Input` is the platform's text field. Kana to kanji not tried.
B4 can (Mac), own-drawn (iPhone) [read]. `Command` filters natively in a `Dialog`, drawn by the app; the iPhone search sheet is a `Sheet` with an `Input`.
B5 can [read]. `Menu.popup` (a system menu) on the Mac, `ContextMenu` items as the system's context menu on the iPhone.
B6 can [read]. The board's undo is the core's.
B7 can [ran the bridge]. Calls into `lab-core` through the nshm; no board write was tried.
R1 can [read]. `TextView`: headings, lists, tables, quotes, code blocks.
R2 can [read]. `TextView` highlights `rust` and `ts` fences.
R3 can [read]. `Plot` with `Line`, `PlotAxis` and `onHoverChange`, nsh's own chart.
R4 can [read]. A `selectable` `TextView` selects across its blocks.
R5 own-drawn [read]. No system find bar: `searchMatches` highlights, the field and the stepping are app code.
R6 own-drawn [read]. No table of contents: headings have anchors, the list and the jump are app code.
T1 can [ran light and dark headless]. `setColorScheme` with `system`.
T2 can [read; forced values ran]. Not reported by nsh; the nshm asks the system.
T3 can [read]. `setTheme` restyles the running app.
T4 can [read]. `glassEffect` or a solid fill, switched by the app.
T5 can, app-defined [read]. Number tokens in the theme, changed with `setTheme`.
T6 can [read]. App layout over the tokens.

## For rows after this one

- **A young project.** First commit 2026-10-14, releases weekly. Every bump can move APIs.
- **Its dependency pins meet the core's.** `ureq` did; a later core dependency can again.
- **Frames on a locked console.** A probe that waits for a display frame waits until the console is unlocked, on nsh's Mac backend.
- **Upstream candidates, not filed:** no increased-contrast signal; the narrow `ureq` requirement.
