# imageio: agent notes

Display-size JPEG thumbnails behind a safe API, and a disk cache that hands out file paths. Plan row `nl-core-imageio`.

- `thumbnail(bytes, max_edge)` and `thumbnail_rgba`: sRGB, never upscaled, EXIF Orientation applied (display frame). `decode`: full raster, Orientation not applied.
- Backends: ImageIO (`src/ffi.rs`) is the default on macOS and iOS; `portable` (`zune-jpeg` + triangle resize) is compiled on every OS and is the baseline the ImageIO backend is tested against. `BACKEND` names the one in use. JPEG only on the portable path.
- `cache::Cache`: `thumb_path(key, edge, load)`, key = the caller's content hash, file `<dir>/<aa>/<key>-<edge>.jpg`, quality 85, temp name then rename, one decode per key at a time, oldest-mtime eviction above the cap (the lab uses 1 GiB), `wipe()`. A hit calls no `load`.

## Binding rules

- **`unsafe` only in `src/ffi.rs`** (`#![allow(unsafe_code)]` there). The crate sets `unsafe_code = "deny"` in its own `[lints]`, not `workspace = true`: `forbid` cannot be relaxed further down. Every unsafe block carries a `// SAFETY:` proof and does one unsafe operation.
- The exported API stays safe for any thread and any bytes: caller bytes are copied into the `CFData`, CF objects are held as `CFRetained`, each operation runs in its own `autoreleasepool`.
- The ImageIO dependencies sit in the `cfg(any(target_os = "macos", target_os = "ios"))` table; the crate depends on no workspace crate.
- `lib.rs` carries the provenance line of the copied code. Keep it, and name no private repo, host or device anywhere in the crate.

## Targets

macOS and iOS use ImageIO; every other OS uses `portable`. Check iOS on the dev host with `scripts/apple-slot cargo check --locked --target aarch64-apple-ios -p imageio` (and `aarch64-apple-ios-sim`) from `core/`. Tests run on macOS and Linux: `make core-test`. They include the leak test (RSS must not grow by 32 MiB over 1000 thumbnails): keep it green when touching `ffi.rs`.
