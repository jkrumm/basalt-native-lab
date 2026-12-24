# Tauri arm: agent notes

Read before you edit anything under `arms/tauri/`. Moved from the root AGENTS.md unchanged.

## Layout and rules

`arms/tauri/` builds two binaries from one frontend: `web/` (React 19 and basalt-ui 3, Vite), `app/` (the `lab-tauri` crate: the
shell, the port, the image scheme, linked to `lab-core`), `cef/` and `wry/` (a thin binary and an `arm.toml` each, one
runtime per Cargo workspace and `target/`). `actions.json` is the one action table: the native menu is built from it
(`app/src/actions.rs`) and the frontend registers the same ids with `defineCommands` (`web/src/lab/commands.tsx`); the
accelerators are the menu's, no command carries a chord. Motion is `motion/react` on the one SPEC SH6 spring
(`web/src/lab/spring.ts`); the router's own view transition is off, and the thumbnail-to-viewer flight is `routes/photos/-flight.tsx`. Glass is `AppShell material` from Theme › Glass; wry also lays Tauri's Liquid Glass window effect under a transparent page (`wry/tauri.conf.json`, cleared paint in `web/src/index.css`), while the CEF webview is opaque and gets the CSS glass only. `thumbSrc(id, px)` (`web/src/lab/image.ts`) is the one image
transport. Photos is `web/src/routes/_app/photos.tsx` over its parts in `routes/photos/`;
its reads are `web/src/queries/photos.ts` and `app/src/photos.rs`. The Board is `web/src/routes/board/` (the `-` prefix keeps the router off) over one command, `lab_board`
(`app/src/board.rs`): an `Op` in, the whole board out, undo and redo being the core's history. Reader is `web/src/routes/_app/reader.tsx` over `routes/reader/`; its corpus is
`dataset/reader`, shipped as the bundle resource `reader/` (both `tauri.conf.json`; `LAB_READER` overrides) and read by `app/src/reader.rs`. CEF's configured height is the content's, wry's the window's: CEF has 768 and wry 800, both a 1280 x 800 window. Before you edit the app, read [web/AGENTS.md](web/AGENTS.md) and
[web/DESIGN.md](web/DESIGN.md). Checks: `make tauri-web-check`, `make tauri-test`; builds:
`scripts/apple-slot --build make tauri-build ARM=cef|wry`. `arms/tauri/hello` stays the spike's twins; the measured
floor twins are `tauri-*-hello` (`arm-hello.toml`): this app built with `LAB_HELLO=1`, every screen `web/src/lab/hello.tsx`, an
empty database. `testability/headless.ts` is the arm's `[testability]`: the built page in headless
Chrome over a mocked Tauri IPC, so a new command the Board needs gets an answer there.

