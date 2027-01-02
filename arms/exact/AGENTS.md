# Exact arm: agent notes

Read before you edit anything under `arms/exact/`. Exact is younger than your training: take no Contract syntax from memory.
Read the guide in the pinned clone (`~/BasaltLab/exact/<commit of pin.toml>/docs/site/pages/`), then let the CLI answer:
`make exact-check` needs no Xcode and takes seconds. What Exact can do per SPEC item: `docs/spikes/exact.md`.

## The app

- `app/` is exact-mac and exact-ios. `twin/` holds the files laid over it for the hello twins: empty pages and a stub in place
  of `local/lab` (`scripts/exact-build.sh`). `exact check` compiles no Swift: after a change to the twin or `app/modules` run
  `make exact-swift-check` (part of `make check-branch`). A page belongs in `app/pages/`, never in the shell, else the
  twin carries it and is no floor. A name the shell takes from a page or from `local/lab` has to exist in the twin too.
- A page is drawn under `PageBar` (title, search, light and dark switch) and has one `port-mark`. Its own parts lie beside it
  as `pages/<page>-<part>.contract`: `components/` is the shell's, and the twin carries it.
- Every action is a menu item at the end of `app.contract`, beside the button that has no shortcut of its own; a page's own actions are menu buttons in the page.
- `app.forma` holds the colour roles and is generated: after `make tokens` run `make exact-design`. Contrast and accent are its
  modes (`setMode`); a colour role such as `AccentColor` may not vary by one, so the root's `accent-color` tints the controls.
- The Theme choices (scheme, contrast, accent, glass, density) are states of the shell and reach a page by `inject`.

## Motion

- `app/motion.contract` holds every motion (SH6, SH7): take one of its styles, write no curve of your own. Styles take
  literals only, and `make exact-motion-drift` holds each to the literal the test `motion_spring_params` expects.
- A computed `transition` (a `when env.reducedMotion:` rule too) is refused on the Apple hosts, which end transitions at once
  under Reduce Motion by themselves. The Mac transitions no `border-color`: a selection ring is a box that fades.
- SH7 is one `sharedElement` name in one place at a time: the grid cell drops its picture while the viewer shows that photo.
  A change that swaps the name without a move (a step in the viewer) runs `motion(transition="none")`.
- `exact test` plays no spring and no shared element, and a hidden window runs no animation: watch motion on a screen.

## The port

- `modules/port` (Swift) is docs/PROTOCOL.md section 4. `start()` runs the launch arguments before the first page shows.
- `port-mark` posts `lab.ready` once its page's `ready` turns true and `lab.presented` when `reaction` moves, both on the frame that
  shows the cause. Count `reactions` up in the action itself, and set `ready` from laid-out data. Those are the measured numbers:
  read `spec/comparability.md` first.
- `local/lab` (Rust, `arms/exact/modules/lab`, read its `AGENTS.md`) is the one way to `lab-core`. Its data lies where Exact
  says: `LabFolders.swift` repeats that path for `--lab-reset`, so check it when the pin moves.

## Contract, learned the hard way

- An action pays a `derive`'s list steps again on each read and may take 65,536: over the 10,000 photos, read the list
  into a local once (`pages/photos.contract`). Past the limit the action is refused, which only a run shows.
- `pan=` reports the distance since its last call (add it up), a `gesture`'s `PanEvent` the whole travel.
- iOS and macOS take different pointer attributes: `pages/photo-surfaces(.ios).contract`, picked `by platform`.
- The debug Mac app's control socket (`testability/headless.sh`) presses, keys and snapshots; a menu-only button is not
  there to press.
- A module call takes its arguments by name. `??` takes an option type only. An app-level `fn` is one expression.
- `visitVisible()` works in a `when` only, so a page gets `shown` from the shell.
- A test needs `clock settle` after its answers, and answers both modules (`cataloguePage` too, whatever screen it opens); one that opens Theme answers `themeSets` and
  `accentPresets` too.
- An action reads a state as it was before the action, also through the actions it calls (`analyze-read-after-assign`).
- On the iPhone `scrollIntoView` to rows a virtualized list has not measured stops short: scroll again 200 ms later
  (`app/pages/reader.contract`, `land`).
- A virtualized `list` holds exactly one `for`, and its row takes no `position`. A row of another kind is an item of the
  list with an id of its own.
- A test sees no `read` call in `expect sent`, and opens a context menu with `tap "id" contextmenu keyboard`.

## Drag on the Mac

Measured with real mouse events in a macOS VM; the control socket cannot drag.

- A release on a `link` runs no `drop` (expo/exact#18693). The board lays a box over each card while one is dragged.
- A drag event that arrives right after the page changed can be lost: aim with `dragover`, which repeats, and use no
  `dragleave`. A long fast drag can still stop receiving events, which is why B2 is `blocked`.

## Builds

- The CLI refuses an iPhone app from a checkout (it wants a host pack, and a pack holds no Swift module). `exact-apple-tool`
  links it: `scripts/exact.sh apple-tool`, used by `exact-build.sh`. Its product lies in the shared checkout, so two worktrees
  that build for the phone at once can hand each other the wrong app.
- A release-profile build (`exact-build.sh release`, `unsigned`, `sim`, `device`) runs one cargo job for its memory peak
  (not on CI); a cold Mac release then takes about 20 min on a busy host.
- A first build takes the better part of an hour, a release after it minutes. Only a debug Mac build has the control socket
  that `testability/headless.sh` talks to.
- While `arm-ios.toml` holds `hold`, the phone build is signed without the App Group and finds no photos. Delete `hold` once the
  group is ticked for the bundle id.
