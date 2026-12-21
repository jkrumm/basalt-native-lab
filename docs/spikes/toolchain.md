# Toolchain spike (nl-spike-toolchain)

Result: every Apple arm builds through one wrapper, `scripts/apple-slot`, and one Rust-to-Swift path, the hello core under `spikes/hello-core` built by `arms/swift/hello/build.sh`. The path ran end to end on the dev host, including install and launch on the paired iPhone. Row of the result table that came true: **phone install and launch work**. `nl-core-ffi` copies `build.sh`; `nl-deliver-ios` and `nl-harness-ios` reuse its devicectl calls (`ios-run`). The installed `uniffi-bindgen` works, so `nl-core-ffi` calls it and needs no bin target in `core/ffi`.

## Pins

| tool | version |
|-|-|
| rustc | 1.99.1, pinned by `rust-toolchain.toml`, which now also lists the targets `aarch64-apple-ios` and `aarch64-apple-ios-sim` |
| uniffi crate and `uniffi-bindgen` | 0.32.0 (`cargo install --locked uniffi@0.32.0 --features cli`; 0.33.0 exists, 0.32 matches OpenBoard and is the version every arm shares until a row bumps it) |
| tokei | 15.0.0 (`cargo install --locked tokei@15.0.0`) |
| cargo-nextest | 0.9.152 |
| xcodegen | 2.49.1 |
| sccache | 0.21.0 |
| Xcode, Swift | 27.1, 6.4 |
| Mac | Mac14,12, macOS 26.7 |

`make doctor` (`scripts/doctor.d/toolchain.sh`) checks that each tool is present and that `uniffi-bindgen` reports 0.32; the other versions are recorded here.

## Path

1. `cargo build --release --target` for `aarch64-apple-darwin`, `aarch64-apple-ios`, `aarch64-apple-ios-sim`: static libs.
2. `uniffi-bindgen generate --library <macOS .a> --language swift`, run from inside the crate (library mode calls `cargo metadata`). It reads a static library; no cdylib is built.
3. `xcodebuild -create-xcframework` over the three libs, with the generated header and a `module.modulemap`.
4. Mac: SwiftPM package (`binaryTarget` over the XCFramework, the generated Swift as a target), wrapped into a bundle with id `com.jkrumm.basaltlab.swift.hello.mac`; it prints `hello from core, Mac`.
5. iPhone: xcodegen project, development-signed headless with the App Store Connect team key (`-allowProvisioningUpdates`, generic iOS destination), bundle id `com.jkrumm.basaltlab.swift.hello.ios`. `devicectl device install app`, then `device process launch --console --terminate-existing` printed `hello from core, iPhone`; the screenshot is [toolchain-iphone.png](toolchain-iphone.png) (status bar cropped, the repo is public).

`make hello-core | hello-mac | hello-ios | hello-ios-run` run the steps, each inside `scripts/apple-slot`.

## Facts the later rows need

- The iPhone build needs no phone at hand (generic destination); install and launch need its screen on and the passcode entered. With a destination naming the device, `xcodebuild` waited a minute and failed because the device was locked.
- The hello app exits by itself after 12 s (`--lab-exit-after <s>`), so a `--console` launch returns.
- No portal step was needed: the team's wildcard development profile signed the app. A row that needs an App Group or push first needs the App ID and that capability set in the Apple developer portal.
- The shared Apple lock path is not in git: `APPLE_LOCK=<path>` in `~/.config/basalt-native-lab/env`, or in the environment. `scripts/apple-slot` exits 2 without it, 75 when the lock or slot does not come in `APPLE_LOCK_WAIT` seconds.
- A factory test slot for an Apple step waited 2 to 21 minutes on a busy host. Run all Apple steps of a session in one `apple-slot` call.

## Clean hello-core build, three targets, release

Measured under a host load near 40 (other leads building), so read the ratios, not the seconds.

| run | wall time |
|-|-|
| sccache off | 23 s |
| sccache on, empty cache | 24 s |
| sccache on, warm cache | 4 s |

sccache costs nothing on a cold build and takes a repeat build from 23 s to 4 s. `build.sh` enables it when installed, with `CARGO_INCREMENTAL=0`, never in `.cargo/config.toml`; `LAB_SCCACHE=0` turns it off. `PROTOCOL.md` section 2 measures the clean-build KPI with sccache off.
