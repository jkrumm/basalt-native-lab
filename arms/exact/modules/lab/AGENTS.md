# The Exact arm's module: agent notes

One module, `local/lab`, over all of `lab-core`, `imageio` and `core/theme`, shared by every app under `arms/exact/`.
`module.contract` is its surface (the names of `core/ffi`, plus `board` and `search`, which
answer what one screen needs in one call), `rust/lib.rs` only converts types, `core/` holds the logic and its
tests: `make exact-module-test`.
`core/ffi`'s `set_control`, `stall_tick`, `input_delay` and signpost calls are left out on purpose: they are the lab port's
(launch arguments, `lab.stall`), which the arm's shell row owns and wires per platform. `check-fast` runs `exact-module-check`; only an `exact build` or `dev` compiles `rust/lib.rs`.

## What Exact does, at the pin

- **No linked module.** `scripts/exact.sh` copies `module.contract` and `rust/` into `arms/exact/<app>/modules/lab` (git
  ignores it) for an app whose `app.json` lists `local/lab`. Edit here, never the copy; `exact dev` does not see an edit
  here until it restarts. An app with a Swift provider of its own there, the hello twin, keeps it and gets no copy: a call the
  shell starts to use goes into that stub too. `rust/Cargo.toml` names `core/` as seen from the copy, so nothing builds `rust/` in place.
- **`rust/Cargo.lock`** is renewed in a copy (`cargo metadata --offline` with the pin's Rust), then copied back.
- **A provider reads files only inside crates it names**: hence `dataset/Cargo.toml` and `tokens/Cargo.toml`.
- **An `Err` loses its text on Apple hosts**, so every reply has `error: string?`, and the provider returns `Ok`.
- **Numbers are `number`** (a Rust provider takes no `int` field); `core/` refuses a fraction. No optional argument on the
  iPhone: a negative estimate clears.
- **Calls take keyword arguments** in Contract: `cards(columnId=1)`.
- **`thumbPath` and `thumbPaths` are streams**: the decodes run on a pool of one thread per core, newest first, on both
  platforms (`context.later` runs inline on the iPhone). The other calls run on the module's own thread, one at a time.
- **An `image` reads only `app:/data`, `cache` and `tmp`**, so thumbnails lie under the app's data folder, outside this
  module's own, and are handed out as `app:/data/thumbs/…`.
- **A list row owns no resource, and only the root component opens a stream**: the grid and the filmstrip each ask for a
  window of ids in one `thumbPaths` call held by `app.contract`.
