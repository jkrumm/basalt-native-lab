# Rune arm: agent notes

One crate for the Mac and the iPhone (`app`, package `lab-rune`) and its floor twin (`hello`: the same shell and port,
empty screens, no core). Rune is pinned by rev in `Cargo.toml`; read its source in `.rune-src`
(`scripts/rune-ios.sh src`) before using an API.

- `app/src/lib.rs` state and the per-frame `poll`; `shell.rs` the Mac and iPhone layouts; `mac.rs` window, menu and menu bar
  extra; `actions.rs` the one table of actions (a new action goes there, SH4); `port.rs` + `lab.c` the port
  (PROTOCOL.md section 4); `kit.rs` the basalt tokens on Rune's Kit.
- `due.rs` the pure due-date rules and the notification port, `due_view.rs` the date control and the "Due" screen,
  `due.m` the system date picker and pending notifications (Rune only posts at once). A test hands `State::due` a clock
  and a recording notifier; the headless runtime runs no `poll`.
- A card action is one entry of `actions.rs` with `card` set: the context menu, menu bar, palette, search sheet and
  shortcuts read it from there.
- `board.rs` the Board. Its cards move by Rune's element drag payload, not the kit's `sortable`: that one cannot drag
  between several virtualised lists. A held touch lifts the payload, so the iPhone's context menu opens when a card is let
  go on itself.
- A headless test replaces no `TextEdit` under a focused field: select all and type, or the IME's commit is lost.
- `motion.rs` the SH6 spring, the screen fade and the SH7 shared id. In a headless test `Runtime::frame` takes the time
  since the last frame, not a timestamp: a flight sampled after a long step has already settled.
- `photos.rs` the Photos screen, `thumbs.rs` its decode workers and image cache; headless runs decode in place. Four
  workers take visible cells first and in order, then overscan; no disk cache (docs/SPEC.md lets Rune take RGBA).
  Decodes go in with `Pixels::set`, never `set_gpu_only`: Rune re-asks for GPU-only bytes when its atlas rests, and on a
  2x display those decodes never ended.
- `Drag::clicks` restarts between two presses on an element that only drags: pair double-clicks yourself there.
- `theme.rs`: the Theme settings and screen. Every bar takes its fill through `theme::surface`; a Mac material shows what is
  behind the window, so no ancestor of one may paint a fill, and a surface over content (palette, menus, find bar) takes
  `theme::frosted` or `theme::frosted_menu` instead.
- `reader.rs`: the Reader. A virtual list keys each row's root itself (a handler's target is a child of it), and the kit
  chart's hover bands take a finger's press, so only the Mac has them. The corpus is read from the bundle's `reader/`
  (both bundle scripts copy it), else from `dataset/reader`.
- The layout follows `State::phone`, not the target, so headless trees and tests cover both (scenes `shell`, `shell-phone`).
- A signpost goes out once its frame is shown: on the Mac from `Tx::after_presented`, on the iPhone in the poll after
  the one that armed it (`Pending`). A discarded frame
  (window not in front yet) sends none; `lab.ready` asks again for a later one.
- Builds are slow (a cold release about 40 min): `make rune-check`, `rune-build`, `rune-hello-build`,
  `rune-ios-build [TARGET=device] [PKG=lab-rune-hello]`. For a fast loop on a warm tree:
  `factory slot run --quick -- cargo nextest run --locked` in `arms/rune`. A new worktree's `target/debug` cloned
  (`cp -cR`) from the main checkout's, own sources touched, turns the cold test build into under a minute.
- Headless tests are modules under `app/src/tests/`, in the library's one test binary; no `app/tests/*.rs`, and the `bin`
  targets stay `test = false`. Each test binary links the whole of Rune (about 1.2 GiB) and cargo runs one link per job.
- A changed layout moves the `[targets]` of `arm.toml` and `arm-ios.toml`: read them off the tree (`Runtime::elements`).
- `rune-ios` keeps its keys in `arm.toml`'s `[rune-ios]` table and in `arm-ios.toml`; keep both equal.