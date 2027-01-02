# NitroUI arm: agent rules

`app/` is one iPhone app, React and TypeScript on Hermes over UIKit views (NitroUI 0.8.0, no React Native). The API at the
pin is newer than model training: read `docs/content/docs/` of github.com/margelo/nitro-ui at tag `v0.8.0` before writing.
What the stack can do per SPEC item: `docs/spikes/nitro.md`.

## Layout

- `app/src/`: `App.tsx` (tabs, a stack per tab, the sheets), `port.ts` (the lab port), one page per screen in `pages/`;
  what a screen is made of sits in `photos/`, `board/` (the core logic), `reader/` and `theme/` (the `.ts` files without
  native imports are what `tests/` runs).
- `app/Modules/LabNative/`: the one Nitro module. `LabPort` is PROTOCOL section 4; `LabStore` is `lab-core`; `LabBox` is a
  container view with UIKit's drag and drop, context menu, end of text editing and paging, none of which NitroUI 0.8.0
  has; `LabTextView` is the Reader's selectable rich text.
- `app/ios/` is the app's own Xcode project (committed). `.nitro/` and `nitrogen/generated/` are generated.

## Rules

- The module links `core/ffi`'s XCFramework and generated Swift through the symlinks `core-ffi` and `core-swift`: the core's
  Swift package needs iOS 17 and the generated app package is iOS 16.
- A `LabStore` call runs on the main thread, which is also JavaScript's: anything slow (thumbnails above all) returns a promise
  and works off it.
- A colour comes from `useTheme()` (`theme/use.ts`), which follows scheme, contrast and accent live.
- A screen calls `useScreen(screen, onSearch)`: it installs the search field and scheme toggle and posts `lab.ready`. A
  page that loads its content later posts it when that content is on screen.
- Wrap a gesture or callback that changes the screen in `react()`, so `lab.presented` counts it.
- Give a sideways `ScrollViewContent` an explicit width: left to its children it stays viewport-wide, so a programmatic
  scroll still moves it and a swipe does not.
- `make nitro-testability`'s `input` verb (`testability/Headless.swift`) is also the Board's device test (B2 to B7, edit and
  move after a relaunch). It reads texts from one snapshot: element-by-element queries race the recycling lists.
- iOS 27 never calls an app with a context menu up idle, and XCUITest sits out 60 s per event: in `Headless.swift` every
  event on a menu goes through `menu(on:)`, which skips that wait and pauses instead.
- `testability/slim-sim.sh` is for the hosted Mac: it switches off the simulator's background services before its first
  boot, without which the tests starve there; `arm-swift.yml` runs it too. Never run it against the dev host's simulator.
- Before a Photos grid, signpost or control change, read `spec/comparability.md`.
- Thumbnails: `ios/photos/Thumbs.swift` decodes 4 at a time off the main thread, newest request first, so visible cells go
  before those scrolled past. `Image` takes them through an `ImageLoader` that caches nothing.
- What NitroUI has no component for stands in `ios/photos` (`LabZoom`, a view), in `ios/HybridNativeLabBox.swift` (`LabBox`,
  the Board's view) or in `LabPort` (bar buttons).

## Commands

| Command | Does |
|-|-|
| `make nitro-check` | pins, shellcheck, types, bun tests |
| `make nitro-build` | the simulator build |
| `make nitro-testability` | `tree`, `a11y`, `input` with XCUITest on the simulator; `input` walks Reader and Theme |
| `make nitro-device` | the development-signed iPhone build (`LAB_HELLO=1`: the twin) |

The hello twin is the same project built with `LAB_HELLO=1` (`app/env/hello.env`, `src/hello.tsx`): never build both at once.
The device build needs the App Group (`ios.appGroup` in `app/app.json`) on the App ID in the developer portal;
the hello twin, which opens no core, signs without it.
