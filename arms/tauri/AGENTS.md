# Tauri arm: agent notes

Read before you edit anything under `arms/tauri/`. Moved from the root AGENTS.md unchanged.

## Layout and rules

`arms/tauri/` builds two binaries from one frontend: `web/` (React 19 and basalt-ui 3, Vite), `app/` (the `lab-tauri` crate: the
shell, the port, the image scheme, linked to `lab-core`), `cef/` and `wry/` (a thin binary and an `arm.toml` each, one
runtime per Cargo workspace and `target/`). `actions.json` is the one action table: the native menu is built from it
(`app/src/actions.rs`) and the frontend registers the same ids with `defineCommands` (`web/src/lab/commands.tsx`); the
accelerators are the menu's, except Cmd-A: `photos.select-all` has none and the page binds `Mod+A` (`PAGE_CHORDS`), since a menu key reaches the page a round trip late.
The title bar follows the page's scheme (`lab_window_theme`, `followWindowScheme` in `routes/theme/-state.ts`). Motion is `motion/react` on the one SPEC SH6 spring
(`web/src/lab/spring.ts`); the screen arrival (`ScreenSpring`, `routes/_app.tsx`) stays off the Web Animations API with an `onUpdate`, because WKWebView keeps a removed element that `Element.animate` ran on; the router's own view transition is off, and the thumbnail-to-viewer flight is `routes/photos/-flight.tsx`. Glass is `AppShell material` from Theme › Glass; wry also lays Tauri's Liquid Glass window effect under a transparent page (`wry/tauri.conf.json`, cleared paint in `web/src/index.css`), while the CEF webview is opaque and gets the CSS glass only. `thumbSrc(id, px)` (`web/src/lab/image.ts`) is the one image
transport. Its requests wait in one queue (`app/src/image.rs`, up to 8 workers): the thumbnails on screen first, else the newest, and the grid reports its cells (`lab_thumb_window`) so one that left is dropped. An input goes through `react` (`web/src/lab/port.ts`), which holds the input-delay control's time before the reaction paints; basalt's sidebar and appearance rows have no seam, so `reactToClick` hears their clicks on the way down. `--lab-reset` also empties the bundle id's `Library` folders of the web engine (`state::wipe_web`, before the engine starts). Photos is `web/src/routes/_app/photos.tsx` over its parts in `routes/photos/`;
its reads are `web/src/queries/photos.ts` and `app/src/photos.rs`. The Board is `web/src/routes/board/` (the `-` prefix keeps the router off) over one command, `lab_board`
(`app/src/board.rs`): an `Op` in, the whole board out, undo and redo being the core's history. Reader is `web/src/routes/_app/reader.tsx` over `routes/reader/`; its corpus is
`dataset/reader`, shipped as the bundle resource `reader/` (both `tauri.conf.json`; `LAB_READER` overrides) and read by `app/src/reader.rs`. CEF's configured height is the content's, wry's the window's: CEF has 768 and wry 800, both a 1280 x 800 window. Before you edit the app, read [web/AGENTS.md](web/AGENTS.md) and
[web/DESIGN.md](web/DESIGN.md). Checks: `make tauri-web-check`, `make tauri-testability` (the arm files' Board targets against the built page), `make tauri-test`; builds:
`scripts/apple-slot --build make tauri-build ARM=cef|wry`. `ios/` is the iPhone trial on wry (`lab-tauri-ios`, its own workspace; not an arm: no arm file, no PARITY section, no figures, no gate compiles it): `scripts/apple-slot --build scripts/tauri-ios.sh sim` and `scripts/apple-slot scripts/tauri-ios.sh device` (signed ipa in `~/.local/state/basalt-lab/iphone-ready/`, 500 photos in the bundle). Menu and tray are cut there with `cfg(target_os = "ios")` in `app/`. `arms/tauri/hello` stays the spike's twins; the measured
floor twins are `tauri-*-hello` (`arm-hello.toml`): this app built with `LAB_HELLO=1`, every screen `web/src/lab/hello.tsx`, an
empty database. The `full-rate` cargo feature of `wry/` (`FULL_RATE=1`, overlay `wry/tauri.full-rate.conf.json`) builds
`Basalt Lab Tauri Wry 120`: the same arm with WebKit's near-60 fps cap off through private API (`wry/src/full_rate.rs`), its
own bundle id and data directory. It is a trial beside the arm, not an arm: nothing measures or deploys it.
`testability/headless.ts` is the arm's `[testability]`: the built page in headless
Chrome over a mocked Tauri IPC, so a new command the Board needs gets an answer there.

