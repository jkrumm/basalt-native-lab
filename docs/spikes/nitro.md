# Spike: NitroUI

Plan row `nl-nitro-hello`. NitroUI 0.8.0 (MIT): React and TypeScript on Hermes, on the main thread, creating UIKit views
without React Native. iPhone and Android, no Mac target. Written 2026-12-29 on the dev host under load.

**Outcome:** `lab-core` is reached and the app starts in the simulator, so the arm `nitro-ios` exists (`arms/nitro`).

## Pin

| What | Value |
|-|-|
| `nitro-ui-core`, `-renderer`, `-navigation`, `-glass`, `-runtime`, `-cli` | 0.8.0 |
| React | 19.3.0 |
| `@react-navigation/core` | 7.24.0 |
| `nitro-ui-tgfx` (the Reader's chart) | 0.5.0 |
| `marked`, `prismjs` (the Reader's Markdown and highlighting) | 18.4.4, 1.30.0 |
| Pinned in | `arms/nitro/app/package.json` and its `bun.lock` |

## The hello

The starter of `create-nitro-ui@0.8.0`, its one screen replaced by a text, a `List` of 10,000 rows, and a
`LiquidGlassView` with a `TapGestureRecognizer` as the button (there is no button component). Built for the simulator
through `scripts/apple-slot` and seen on the iPhone 17 simulator. It is not kept in the repo: the arm replaced it.

## lab-core bridge

Swift reaches the shared Rust core through `LabNative`, a local Nitro v1 module at `arms/nitro/app/Modules/LabNative`
(`.nitro.ts` spec, nitrogen, Swift). From JavaScript, `LabStore` calls the Swift binding of `core/ffi` synchronously.
This worked on the first try, and the app shows the seeded counts (10,000 photos, 800 cards).

The module does not depend on the core's Swift package, which requires iOS 17, because the generated `NitroUIApp`
package is fixed at iOS 16. Instead, it links `LabCore.xcframework` and compiles the generated `LabCore.swift` itself,
through two relative symlinks.

## SPEC items

`can`: a component or API of NitroUI at the pin does it. `own-drawn`: the arm writes it, in TypeScript or in its own
native module or view (a module can register one with `registerView`). `not possible`: neither. Only SH1, SH2, SH5, P1
to P6 and B1 to B7 are built; the rest is read from the pin's docs and sources and not tried.

```text
SH1 can          createBottomTabNavigator (nitro-ui-navigation), SF Symbols; built
SH2 own-drawn    no search field or bar button in the stack options: UISearchController and UIBarButtonItem in the arm's module; built
SH3 not possible a Mac item; NitroUI has no Mac target
SH4 not possible a Mac item; NitroUI has no Mac target
SH5 can          stack option presentation "modal" with sheetAllowedDetents and sheetGrabberVisible; built
SH6 can          View.animateSpring(duration, dampingRatio, changes); navigation keeps the system's motion
SH7 can          SharedElement and the sharedElementId stack option (iOS 18 and later)
SH8 can          system tab and navigation bars; LiquidGlassView and ContainerView (nitro-ui-glass)
P1 can           List (UICollectionView), one row of cells per item; Image with an ImageLoader; built
P2 own-drawn     recognizers are tap, pan and long press only, ScrollView has no zoom: pinch needs an own native view; built
P3 can           List with horizontal; built
P4 own-drawn     no paging on List or ScrollView: PanGestureRecognizer and View animations; built
P5 own-drawn     select mode is app state; its header button comes from the arm's module; built
P6 can           a modal screen with detents; nitro-links opens the link; built
B1 can           a horizontal ScrollView with one List per column; paging is UIKit’s, set from the arm’s view; built
B2 own-drawn     no drag and drop in NitroUI: UIKit’s drag and drop interactions on an own registered view; built
B3 can           TextInput, which reports markedTextRange and no end of editing: an own view hears it; built
B4 can           a modal screen with TextInput and List; matching in TypeScript; built
B5 own-drawn     no context menu component: UIContextMenuInteraction on the same own view; built
B6 own-drawn     the core’s history, with header buttons from the arm’s module; built
B7 can           calls through the Nitro module; built
R1 own-drawn     no Markdown component, and Text takes one string with no styled spans: an own text view
R2 own-drawn     colored spans need the own text view of R1
R3 own-drawn     no chart library: a Canvas of nitro-ui-tgfx
R4 own-drawn     Text is not selectable: the own text view of R1
R5 own-drawn     own search field (SH2) and highlights in the own text view
R6 can           a modal screen and List; the data source's anchor item scrolls to a heading
T1 can           Appearance.setColorScheme and useColorScheme
T2 own-drawn     no contrast in Appearance: the OS setting and an override go through an own module
T3 can           React state over the token presets; the navigation theme follows
T4 own-drawn     LiquidGlassView or a solid View; the system bars stay glass
T5 can           layout values from state
T6 can           View and Text
```

## Hot reload

`nitro-ui start` serves a Debug build with Fast Refresh (the pin's installation page). Not run or timed here, so the arm
files carry no `hot_reload` and the cell stays pending.

## How a test finds a view

Tests find views by their visible text: XCUITest sees each `Text` as a static text labelled with that text. NitroUI 0.8.0
has no test id, and no accessibility label or trait on a view. A tappable view is therefore not a button in the
accessibility tree, while the system bars and the arm's own bar button are.

`arms/nitro/testability` drives the app with XCUITest on the simulator. The arm does not use `nitro-ui-harness`, which
runs tests inside the app.

## Build seconds and size

One run each on a loaded host, not lab figures.

| What | Value |
|-|-|
| The hello, simulator Release, cold | 6 min 16 s |
| The arm, simulator Release, cold, with the core's three Rust targets and a slot wait | 9 min 55 s |
| The hello's simulator bundle | 22 MiB |
| The arm's simulator bundle | 32 MiB |
| The arm's unsigned device bundle | 32 MiB |
