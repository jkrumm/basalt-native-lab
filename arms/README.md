# Arms

Each arm directory holds one `arm.toml` per measured arm id (`arms/tauri/` holds two). The harness discovers arms only
through these files.

```toml
id = "swift-mac"            # PROTOCOL.md section 1
platform = "macos"          # macos | ios
stack = "swiftui-appkit"
bundle_id = "com.jkrumm.basaltlab.swift"
build = "make -f mk/swift.mk build-mac"          # release build, run inside scripts/apple-slot
app_path = "arms/swift/build/Release/Basalt Lab.app"
hello_build = "make -f mk/swift.mk build-mac-hello"
photos = "virtualized"      # PROTOCOL.md section 3, idioms
pins = { xcode = "27.1", swift = "6.4" }       # every stack pin the arm uses, exact
```

Delivery reads `id`, `platform` and `app_path` (relative to the repo root: where the release recipe leaves the .app) of
each Mac arm. An arm directory holds a Makefile with a `release` target, run as `make -C arms/<dir> release ARM=<id>` inside
the Apple slot (`make arm-release ARM=<id>`); it builds the app at `app_path`, ad-hoc or unsigned, and `make deploy` stamps
the version and Developer ID signs it.

Bundle ids: `com.jkrumm.basaltlab.<rune|swift|tauri-cef|tauri-wry|expo>`, the hello twins add `.hello`.
