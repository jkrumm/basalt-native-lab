# Expo arm: agent notes

`lab/` is the measured app (arm `expo-ios`, `arm-ios.toml`): Expo SDK 58, expo-router native tabs, Uniwind, the shared core
through `react-native-lab-core`. `hello/` is the spike's twin (docs/spikes/expo.md). The
measured floor twin is `expo-ios-hello` (`arm-ios-hello.toml`): `lab/` built with `LAB_HELLO=1`, every tab
`src/lab/hello.tsx`, no core.

## Checks and builds

- `make expo-check`: pins, then the core's React Native package (Apple slot), `tsc`, `bun test tests src`, the line-shape test of the
  port's Swift writers, `expo-doctor`. `check-fast` runs only the script checks, the pins and the hello `tsc` where it is installed; `check-branch` runs all of it where the branch
  changes what the app reads.
- `testability/` holds arm-check's commands (spec/arm-toml.md): the app's routes in jest with the bridge and native
  modules mocked (`make expo-testability`, CI runs it). A new native module or a route that needs one gets its mock there.
- `make expo-build`: simulator Release build. `make arm-device ARM=expo-ios`: the iPhone build.
- `expo.install.exclude` in `lab/package.json` keeps the row's exact pins when the SDK publishes newer patches; a bump is a
  decision of its own.

## Rules

- `src/core.ts` is the only file that imports the bridge.
- No thumbnail call on the JavaScript or main thread: `photos/thumbs.ts` asks `lab-port` (`Thumbs.swift`, a concurrent queue),
  4 at a time, visible grid cells first. `Thumbs.swift` holds its own core handle through Swift bindings that
  `modules/lab-port/ios/core-bindings.sh` generates into the untracked `ios/core/`.
- The card title's keystrokes are stamped, and held by the input-delay control, in `Typing.swift`, which finds the field by
  `testID="board-title-input"`; its `onChangeText` calls no `react`.
- A new tab screen uses `screen-stack.tsx` and `screen-page.tsx`'s signposts: `ready` on focus, `react` for every input.
- A detail opens in the `(sheet)` route group (SH5).
- Every spring is `SPRING` from `src/lab/spring.ts` (SH6).
- SH7: a photo's shared element is `PhotoImage` with `photoTag(id)` (`src/photos/motion.ts`), on the image itself: a moving
  wrapper keeps its child at the source's size. Each screen with one is in a `SharedTransitionBoundary`: the grid's is
  always active, the viewer's turns active once its page is laid out. Without a boundary nothing moves.
- `react-native-reanimated` and `react-native-worklets` are ahead of SDK 58 (`expo.install.exclude`): SH7 needs 4.8, the
  SDK's 4.7.1 has it behind a flag and left the photo invisible.
- Every Uniwind call of the theme settings is in `src/theme/settings.ts`; a new scheme or contrast control goes through it,
  else the next theme change reverts it.
- The Board's drag (`src/board/drag.tsx`) works from positions: every card row has one height (`geometry.ts` `ROW`), and the
  board lays out below an opaque header. A new gesture on a card goes into that hook's composed gesture (the pan, and the double tap beside it), never on the card.
- A card action is declared once, in `src/board/actions.ts`; menus, the search sheet and badges read `offered`.
- Due dates are calendar-day strings (`src/board/due.ts`); `reminders.ts` brings the system's pending notifications in line
  after every change of the cards and logs `lab.due-pending <count>`.
- Keys and a shake reach JavaScript only through `lab-port` (`Keys.swift`, `onPortEvent`).
- Tappable elements carry `testID="<screen>-<element>"`; a native search bar takes none.
- `react-native-enriched-markdown` fetches its grammars in a postinstall (`trustedDependencies`) and reads
  `"enriched-markdown"` of `lab/package.json` at `pod install`: math and video off, a language there needs a grammar it ships.
- `src/reader/*.ts` imports no React Native, so `bun test` covers it.
- The port is `src/port.ts` over `modules/lab-port` (Swift). The stall control runs in the module, on the UI thread: the
  core's `stallTick` called from JavaScript would block no frame.
- `ios/`, `lab/modules/lab-port/ios/resources/`, `ios/core/` and `core/ffi/rn`'s output are generated and untracked; `build.sh` rebuilds
  them, so never edit them.
- A simulator run has no App Group (unsigned): pass `SIMCTL_CHILD_LAB_DATASET_DIR`.
- `plugins/console-log.js` is harness code (`--console` runs), excluded from the LOC count.
