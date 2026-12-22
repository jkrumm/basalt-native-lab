# lab-ffi: agent notes

The one UniFFI surface over `lab-core` and `imageio`, for the Swift arms and the Expo arm. How an app uses it: [README.md](README.md). Rune and Tauri link the crates directly and never come through here.

Checks: `make core-test` (Rust), `make ffi-swift-test` (builds the XCFramework, then the Swift tests), `make ffi-rn` (the npm package; its first run compiles ubrn). What they write is untracked.

## Binding rules

- **uniffi stays at `=0.31.0`** for both bridges: `uniffi-bindgen-react-native` 0.31.0-8 reads 0.31 metadata only (upstream issues 449 and 549). A bump is a plan row that names it and moves Swift and React Native together.
- **Never generate with the installed `uniffi-bindgen`** (0.32, the toolchain spike's). The Swift bindings come from this crate's own bin, `uniffi-bindgen.rs` behind the feature `cli`; the React Native bindings from ubrn's built-in 0.31 generator, which pins the same metadata version.
- **Proc-macros only, no UDL; no `async`, no callback.** Both bridges then need plain calls only. Images cross as file paths, never as bytes.
- **No 64-bit integer on the surface**: React Native turns one into a `bigint`. `records.rs` narrows and reports what does not fit.
- **No lock across a decode.** `thumb_path` drops the database lock before it calls the cache.
- **`unsafe` only in `src/signpost.rs`.** The crate sets `unsafe_code = "deny"` in its own `[lints]`, as `imageio` does.
- A framework `imageio` starts to call goes into `link_frameworks` of `uniffi.toml`, else an app fails to link.
- A new method gets a case in `tests/surface.rs` and in `swift/Tests/LabCoreTests/SurfaceTests.swift`; both generate the same five-photo dataset.
