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

Bundle ids: `com.jkrumm.basaltlab.<rune|swift|tauri-cef|tauri-wry|expo>`, the hello twins add `.hello`.
