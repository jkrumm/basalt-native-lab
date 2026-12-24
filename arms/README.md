# Arms

Each arm directory holds one `arm.toml` per measured arm id, and beside it the file of the arm's hello twin
(`arm-hello.toml`, `arm-ios-hello.toml`, id `<arm>-hello`), which delivery builds and ships like any arm: the directory's
`release` and `device` recipes read `ARM`. `arms/tauri/` holds two, one level down
(`arms/tauri/cef/arm.toml`, `arms/tauri/wry/arm.toml`): an arm file sits in `arms/<dir>/` or `arms/<dir>/<sub>/`. The harness
discovers arms only through these files.

```toml
id = "swift-mac"            # PROTOCOL.md section 1
platform = "macos"          # macos | ios
stack = "swiftui-appkit"
bundle_id = "com.jkrumm.basaltlab.swift.mac"
build = "scripts/apple-slot --build make swift-build-mac"  # release build
app_path = "arms/swift/build/Release/Basalt Lab.app"
photos = "virtualized"      # PROTOCOL.md section 3, idioms
family = "single"           # what the harness reads, [targets] and [testability] too: spec/arm-toml.md
pins = { xcode = "27.1", swift = "6.4" }       # every stack pin the arm uses, exact
```

Delivery reads `id`, `platform` and `app_path` (relative to the repo root: where the release recipe leaves the .app) of
each Mac arm. An arm directory holds a Makefile with a `release` target, run as `make -C arms/<dir> release ARM=<id>` inside
the Apple slot (`make arm-release ARM=<id>`); it builds the app at `app_path`, ad-hoc or unsigned, and `make deploy` stamps
the version and Developer ID signs it. The version counts the commits of the first path segment (`arms/tauri` for both Tauri arms).

`hold = "<reason>"` in an iPhone arm's file, for a step only the owner can do, makes `make deploy` skip that arm and `make verify`
report it pending with the reason instead of stale; `FORCE=1` builds it anyway.

An iPhone arm's file (`arm-ios.toml`, `platform = "ios"`) carries the same keys plus `bundle_id`, which delivery matches against the
apps the phone reports; `app_path` is the development-signed .app. Its directory's Makefile has a `device` target, run as
`make -C arms/<dir> device ARM=<id> LAB_VERSION=0.1.N LAB_SHA=<sha>` (`make arm-device ARM=<id>`). It runs outside the Apple slot, so the
recipe takes it itself: a compile under `scripts/apple-slot --build`, signing under `scripts/apple-slot`. The build
itself stamps `CFBundleShortVersionString` and `LabSha`, because a stamp after signing would break the signature.

Bundle ids: `com.jkrumm.basaltlab.<rune|tauri-cef|tauri-wry|expo>` and, for the one Swift project, `com.jkrumm.basaltlab.swift.<mac|ios>`; the hello twins add `.hello`.
