# Native Shell arm: agent notes

Read before you edit anything under `arms/nsh/`. nsh is younger than your training: clone the tag in `pin.toml` outside the
repo and read `website/docs/` (`coding-guides.md` first) before using an API. What it can do per SPEC item:
`docs/spikes/nsh.md`. Test with `make nsh-test`; no landing gate runs it (the batch on master runs `arm-nsh.yml` after), so run it after a
change here or to the core's API.

## The app

- `app/` is nsh-mac and nsh-ios. `twin/` is their hello twin: `app/shell.tsx` with empty pages and `lab-nsh` without its feature
  `core`. A page belongs in `app/pages/`, never in the shell, else the twin carries it and is no floor.
- Every action is one row of `app/actions.ts`; the menu bar and the shortcuts read that table.
- Dynamic Type grows text, never lengths: a box that holds text takes `min-h-*`, never `h-*` (a text field cannot size to its text: scale its height by `fontScale()`), and a row
  that no longer fits stacks or wraps on `largeText()` (`components/large-text.ts`). `pages/large-text.test.tsx` holds Board and Theme to it.
- A screen calls `announceReady` when its first rows are laid out, and changes state through `react`, which posts
  `lab.presented`. Read `spec/comparability.md` first: those two calls are the measured numbers.
- A text field's `onChange` reacts through `reactTyped`, not `react`: under `--lab-control input-delay` the key is held before its
  field draws it (`hold_typed_keys` in `ext/lab-nsh`), so `react` would hold it twice.
- The Reader's corpus is not read from the dataset directory in a packaged app: `scripts/nsh-build.sh` copies
  `dataset/reader` into the bundle before it is signed, and `corpus_dir` (`ext/lab-nsh/src/reader.rs`) prefers that copy.
- `reveal` and `TextView.revealRange` leave a `List` alone: scroll it with `scrollToIndex`, where a positive `viewOffset`
  pushes the row down.
- A view with `onPress` is one accessibility element and hides its children: set `accessible={false}` while a field is
  inside it. On the iPhone a label alone makes a view one element too: a labelled container takes `role="group"`.
- Files an app imports must lie in its own directory; what both share as data is inline (the menu bar icon).
- Colours: `tokens.ts` maps every role to a class, `surface.card` as `bg-surface-card`. After `make tokens` run `make nsh-theme`.
- Photos (`app/photos-store.ts`, `thumbs.ts`, `components/photos/`): at most 6 thumbnail calls wait in the core, cells on screen
  first. The viewer lays its image out at its pixels and zooms out to fit, else it would be decoded at the fitted size.
- Motion (`app/motion.ts`): every spring is `SPRING`. A shared element flies only when a keyed view is removed and another
  takes its key in the same commit: `cellKey` drops and regains the cells' keys around the viewer, and the other end wraps
  the viewer's stage, because a TSX `List` renders its rows a commit later. Only `nsh test --trace` shows a flight
  headless (a `LayoutAnimation` with `update: Some`); layout queries report where it ends.

## Tests

- Headless decodes no image (no `onLoad`, `Image.getSize` rejects), so a photo's `lab.ready` is only seen on a device.
- `modules` stand-ins are keyed `"Lab.launch"`: a value is returned at once, a function answers with a Promise.
- On the iPhone a `MenuButton`'s menu is the system's and a headless press does not open it: send its native view the
  `select` event with the item's id as a string (`nativeMenu` in `app/pages/board.test.tsx`).
- The heading role is `header`. The iPhone's tab bar is the system's: headless shows its page, not its items.
- A crate's first headless build takes minutes; later ones take seconds.
- Checks and tests build into `arms/nsh/target`, one per worktree (`scripts/nsh.sh`, `nsh-crate`, both with `scripts/nsh-env.sh`: sccache unless
  `LAB_SCCACHE=0`, the job cap); `.cargo/config.toml` drops the
  dependencies' debug info there (set it back for a debugger or a backtrace with their lines). `package` keeps `app/target` and `twin/target`, which `[kpi_build]` cleans.

## The bridge

`ext/lab-nsh` is the one way TSX reaches the core: `Lab` (the port), then `Photos`, `Board`, `Reader`, `Theme` with `core/ffi`'s
names in camel case, all four behind `core`, like any dependency that links it.

- `Lab.launch` alone opens and seeds the lab, after `--lab-reset` and before the first render: on the calling thread. Any
  other call that touches a file is `async` and runs on a worker.
- In a synchronous module function use `cx.run_on_main_thread`: the prelude's panics there.
- `Photos.thumbPath` runs one decode per core at once, the width of the pool arms/swift decodes on. Waiting calls are served
  in call order and cannot be cancelled, so serving visible cells before the overscan is the Photos screen's work.
- Two writes in flight may land in either order: await a board write before the call that depends on it.
