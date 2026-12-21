# Expo spike (nl-spike-expo): SDK 58, Uniwind themes and a UniFFI core call on the iPhone

bridge=ubrn

Result: `uniffi-bindgen-react-native` (ubrn) 0.31.0-8 bridges the hello core into an Expo SDK 58 app. Row of the result table that came true: **bridge=ubrn**, with four themes switching in free Uniwind. `nl-core-ffi` adds the ubrn config to its one surface; `nl-expo-shell` imports the generated package. One constraint comes with it: ubrn reads uniffi 0.31 metadata only, so the core must be built at uniffi 0.31 for this arm (see Failures).

## Pins

| package or tool | version |
|-|-|
| expo | 58.1.4 |
| react-native | 0.88.2 |
| react | 19.3.0 |
| uniwind | 1.14.1 |
| tailwindcss | 4.3.5 |
| uniffi-bindgen-react-native, @ubjs/core | 0.31.0-8 |
| typescript | 6.0.3 |
| bun | 1.5.0 |
| CocoaPods | 1.17.0 (brew; `make doctor` checks `pod`, bun, cmake, ninja, node) |

Every direct dependency in `arms/expo/hello/package.json` is exact; `bun.lock` pins the rest. The app is a stripped SDK 58 template (no router): `index.ts`, `src/App.tsx`, `src/global.css`, `metro.config.js`.

## Path

1. `make expo-core`: copy `spikes/hello-core` to `build/expo/hello-core` with `uniffi = "=0.31.0"` and the tracked lock `hello-core.uniffi031.lock`, then `ubrn build ios --and-generate --release` from `arms/expo/hello/modules/hello-core`: static libs for `aarch64-apple-ios` and `-sim`, an XCFramework, the TypeScript and C++ bindings and a turbo module (podspec, `ios/HelloCore.mm`, `src/index.tsx`). All of it is generated and untracked; `package.json` (with `codegenConfig`) and `ubrn.config.yaml` are tracked.
2. `make expo-prebuild`: `expo prebuild --platform ios --clean`. Autolinking finds the `HelloCore` pod through the app's `file:./modules/hello-core` dependency; the bridge needs no Expo config plugin.
3. `make expo-ios`: Release build with the JS bundled in, development-signed headless with the team key (as the Swift hello), bundle id `com.jkrumm.basaltlab.expo.hello`.
4. `make expo-ios-run`: `devicectl device install app`, then `device process launch --console --terminate-existing`.

The launch printed, on the paired iPhone (Release build):

```
Running "main"
hello from core, iPhone
themes: light, dark, light-contrast, dark-contrast
theme: dark
theme: light-contrast
theme: dark-contrast
```

The first switch starts from `dark` (the phone's setting), so `light` appears only in the `themes:` line, which lists the app's four names; the other three appear as switches.

All Apple steps run through `scripts/apple-slot`. `make expo-all` runs core, prebuild and ios and prints each step's seconds.

## Themes

Four themes in free Uniwind: `light` and `dark` plus `light-contrast` and `dark-contrast`, each an `@variant` block in `src/global.css` defining the same five variables. `metro.config.js` lists the two extra names in `extraThemes`. A button cycles them with `Uniwind.setTheme`; the active one is read with `useUniwind` and logged. A console launch has no finger, so the app also steps through the four themes once at start.

## clean_build_s

`clean_build_s` = 133 s: core 26 s, prebuild 37 s, ios 70 s, measured on the dev host after removing `arms/expo/hello/ios`, `build/expo/dd` and the generated ubrn files, with `node_modules`, the Cargo registry and the CocoaPods download cache warm. The first prebuild on the host, with a cold pod cache and the host busy, spent 410 s in `pod install`. sccache was on; React Native Core, Dependencies and the Expo modules come precompiled, so the iOS step compiles little C++.

## Console output in a Release build

A Release build prints no JS `console.*` to `devicectl --console`: React Native logs only when `RCT_DEBUG` is on or a log function is set (`React/Base/RCTLog.mm`). The first Release launch evaluated the bundle and printed nothing from JS. Debug is no way out. Its `AppDelegate` takes the bundle from Metro only, so without a dev server the app shows "No script URL provided", even with `FORCE_BUNDLING=1`. The fix is `plugins/console-log.js`, a short Expo config plugin that calls `RCTSetLogFunction` in `AppDelegate.swift` and writes every console line to stderr. It is harness code, not part of the app under test, and `nl-expo-shell` keeps it for `--console` runs; its lines stay out of the LOC count.

## Failures

| attempt | what | error |
|-|-|-|
| A1 | ubrn over `spikes/hello-core` at uniffi 0.32.0 | `Error: Failed to extract data from archive member 'hello_core-….rcgu.o'`, `extracting metadata for '_UNIFFI_META_HELLO_CORE_FUNC_HELLO'`, `Invalid string data`, `invalid utf-8 sequence of 1 bytes from index 49` |
| A2 | same crate copied with `uniffi = "=0.31.0"` | worked |

ubrn 0.31.0-8 pins `uniffi_bindgen = "=0.31"`; the 0.32 metadata layout does not parse. Upstream tracks the bump in uniffi-bindgen-react-native issues 449 (0.32) and 549 (0.33), so none was filed. Path B (an Expo Module in Swift) was not needed. Other failures, none of them in the bridge: the first launch failed with the `Locked` error because the phone was asleep; a launch needs the phone awake and past its passcode, an owner step. The Debug build above failed too.

## Facts the later rows need

- The toolchain row pins uniffi 0.32 for the Swift arms. One core for both bridges means one of two things. Either `nl-core-ffi` pins uniffi 0.31 and every arm generates with a 0.31 `uniffi-bindgen`, or the RN step builds from a 0.31 copy as `build.sh` does here. Until ubrn supports 0.32, the only single version is 0.31.
- ubrn runs through `cargo run` inside its npm package: the first call compiles the ubrn CLI (about a minute), and a Rust toolchain is needed beside Xcode.
- The Release build embeds the JS bundle, so the app starts without Metro.
- The installed app launches only with the phone awake and past its passcode, as for the Swift hello. A launch needs no build, so a harness can retry `devicectl` outside `scripts/apple-slot` until the phone is awake. Behind a busy slot the owner's passcode entry would lapse before the launch.
- The generated `HelloCore.podspec` names the pod `HelloCore`; autolinking needs the library as a `file:` dependency of the app and `uniffi-bindgen-react-native` in `node_modules`.
