# What each stack can render and reach

What a real product hits next separates the six stacks more than the fixed lab app does, and app extensions are the dividing line. SwiftUI and Expo build widgets and Live Activities in, Expo through its first-party `expo-widgets`. Native Shell's packager lists and signs extensions, but the extension is your own Swift. With Tauri and Rune it is all by hand: your own Swift target, embedding and signing, helped at most by a community plugin for Tauri. CEF has no iOS, so no Live Activities. SwiftUI reaches almost every item with Apple's own frameworks, but it targets only Apple platforms.

Media has its own limits. Tauri on CEF's stock build plays no H.264 video, so an app needs its own CEF build with proprietary codecs, and carries the patent licence, or a native player. VP9 did not play behind the locked screen, and that is not settled. Expo's `expo-image`, the image package the lab uses, clips Display P3 red to sRGB, while React Native's own `Image` keeps it. Evidence is graded as tried (run as a probe with a proof), lab (seen in the lab app) or docs (read at the pinned version on 2026-12-26). On the Mac, ten items were run as small probes on each stack that can do them. The screen was locked, so no share sheet or window was seen on it.

Each cell is the answer and its grade: **built in**, **bridge** (a package, a plugin or own native code), **no** (not
possible) or **?** (not known; the note says what settles it). "Bridge" covers very different amounts of work; the notes
say whether the stack's packager helps or it is all by hand. Of 174 answers, 64 are tried, 24 come from the lab arms
and 86 from documentation or pinned source. **tried** is the grade `spec/evaluation.md` calls *probe*. The evidence
path or link of every answer is in `results/evaluation/possible.json`; the probes and how to run them are in `probes/`.

The answers are for the pinned versions: Rune `ff611433`, Xcode 27.1, Tauri 3.0.0-alpha.7 (CEF runtime alpha.8), Expo
SDK 58, Native Shell 0.11.0. Desktop answers are for macOS and Expo answers for the iPhone unless a note says otherwise.

## Rendering and design reach

| Item | Rune | Swift | Tauri wry | Tauri CEF | Expo | Native Shell |
|-|-|-|-|-|-|-|
| Own drawing and shaders | built in · tried | built in · tried | built in · tried | built in · tried | bridge · tried | built in · tried |
| Video | built in · tried | built in · tried | built in · tried | bridge · tried | built in · tried | built in · tried |
| Wide colour | built in · tried | built in · tried | built in · tried | built in · tried | built in · tried | built in · tried |
| HDR | ? · docs | built in · docs | ? · docs | ? · docs | ? · docs | ? · docs |
| Emoji and right-to-left text | built in · tried | built in · tried | built in · tried | built in · tried | built in · tried | built in · tried |
| Large text sizes | built in · docs | built in · docs | ? · docs | ? · docs | built in · docs | built in · docs |
| PDF and Quick Look | bridge · tried | built in · tried | built in · tried | built in · tried | bridge · tried | bridge · tried |
| Liquid Glass | built in · lab | built in · lab | built in · lab | ? · lab | built in · lab | built in · lab |
| Shared-element transitions | built in · lab | built in · lab | bridge · lab | bridge · lab | bridge · lab | built in · lab |
| basalt token reach | built in · lab | built in · lab | built in · lab | built in · lab | built in · lab | built in · lab |

## System APIs and platform reach

| Item | Rune | Swift | Tauri wry | Tauri CEF | Expo | Native Shell |
|-|-|-|-|-|-|-|
| Share sheet | built in · tried | built in · tried | bridge · tried | bridge · tried | built in · tried | built in · tried |
| Several windows | built in · tried | built in · tried | built in · tried | built in · tried | no · docs | built in · tried |
| Menu bar item | built in · tried | built in · tried | built in · tried | built in · tried | no · docs | built in · tried |
| Menus, context menus, shortcuts | built in · lab | built in · lab | built in · lab | built in · lab | bridge · lab | built in · lab |
| Drag and drop with other apps | built in · docs | built in · docs | bridge · docs | bridge · docs | bridge · docs | ? · docs |
| Notifications | built in · docs | built in · docs | built in · docs | built in · docs | built in · docs | built in · docs |
| Widgets | bridge · docs | built in · docs | bridge · docs | bridge · docs | built in · docs | bridge · docs |
| Live Activities | bridge · docs | built in · docs | bridge · docs | no · docs | built in · docs | bridge · docs |
| App Intents and Shortcuts | ? · docs | built in · docs | ? · docs | ? · docs | built in · docs | ? · docs |
| Background work | built in · docs | built in · docs | bridge · docs | bridge · docs | built in · docs | built in · docs |
| Keychain | built in · tried | built in · tried | bridge · tried | bridge · tried | built in · tried | bridge · tried |
| File access | built in · docs | built in · docs | built in · docs | built in · docs | built in · docs | built in · docs |
| Deep links | built in · tried | built in · tried | built in · tried | built in · tried | built in · tried | built in · tried |
| Haptics | built in · docs | built in · docs | built in · docs | bridge · docs | built in · docs | built in · docs |
| Camera | built in · docs | built in · docs | ? · docs | ? · docs | built in · docs | built in · docs |
| In-app purchase | bridge · docs | built in · docs | bridge · docs | bridge · docs | bridge · docs | ? · docs |
| Cost of binding a missing API | bridge · tried | built in · tried | bridge · tried | bridge · tried | bridge · tried | bridge · tried |
| Other platforms | built in · docs | no · docs | built in · docs | no · docs | built in · docs | built in · docs |
| Entitlements and privacy strings | built in · docs | built in · docs | built in · docs | built in · docs | built in · docs | built in · docs |

## Notes

### Own drawing and shaders

- **Rune:** `El::shader` with WGSL.
- **Swift:** Metal fragment shader compiled and drawn (probe on macOS); SwiftUI also has `Canvas` and shader effects. iPhone: Same frameworks; not probed on iOS.
- **Tauri wry, Tauri CEF:** WebGL2 fragment shader drawn; a WebGPU adapter is present.
- **Expo:** `react-native-skia` 2.15.7, SkSL compiled at run time; 30 lines of TSX, no own native code.
- **Native Shell:** The shader element with WGSL, seen in the iPhone simulator.

### Video

- **Rune:** `rune::Player` with `El::video`, frame read headless.
- **Swift:** `AVPlayer`: H.264 played to 0.34 s.
- **Tauri wry:** The `<video>` element: H.264 and VP9 both play (WKWebView).
- **Tauri CEF:** H.264 is missing from the stock CEF build (`canPlayType` no, `DEMUXER_ERROR_NO_SUPPORTED_STREAMS`). An app needs a CEF built with `proprietary_codecs=true ffmpeg_branding=Chrome`, pointed to by `CEF_PATH`, and carries the H.264 patent licence itself, or it plays through a native AVPlayer. VP9 is reported as supported but did not play in the CEF window behind the locked console; not settled. Locked console may have stalled VP9. Settles it: probes/tauri/run.sh cef video on an unlocked console.
- **Expo:** First-party `expo-video` (AVPlayer): status readyToPlay, the frame is on screen.
- **Native Shell:** The video element loads and shows the H.264 clip in the simulator.

### Wide colour

- **Rune:** A Display P3 PNG is stored in the P3 gamut and reads back with its red apart from sRGB red (255 0 0 against 234 51 35). The headless picture is sRGB, so the output to a P3 screen is not proven.
- **Swift:** P3 red reads 1.093 -0.227 -0.150 in extended sRGB after decode. iPhone: Same frameworks; not probed on iOS.
- **Tauri wry, Tauri CEF:** A `display-p3` canvas keeps the P3 red apart from sRGB red. `(color-gamut: p3)` is false on the mini’s virtual display.
- **Expo:** React Native’s own `Image` and a `UIImageView` keep the P3 red in the layer tree. `expo-image` 58.0.19, the package the lab uses, clips it to sRGB with downscaling on and off. Read from the layer tree in the simulator, not from a panel. A simulator screenshot is sRGB and cannot show it.
- **Native Shell:** On macOS the `Image` element hands P3 red to Core Animation unchanged (16384 pixels outside sRGB). iPhone: Not settled: the simulator screenshot is sRGB. Read from the layer tree, not from a panel.

### HDR

- **Rune:** No HDR or EDR surface found in the pinned source; the changelog records 8-bit SDR layers. Settles it: Show an HDR fixture on an EDR display.
- **Swift:** `allowedDynamicRange` on images and AVFoundation HDR playback; the symbol is in the Xcode 27.1 SDKs.
- **Tauri wry, Tauri CEF:** No Tauri source says anything on HDR. Settles it: Show an HDR fixture on an EDR display.
- **Expo:** Neither `expo-image` nor `expo-video` documentation was read for HDR. Settles it: Show an HDR fixture on a phone.
- **Native Shell:** No HDR statement found in the pinned documentation. Settles it: Show an HDR fixture on an EDR display.

### Emoji and right-to-left text

- **Rune:** Emoji sequence, Hebrew, Arabic and Japanese drawn in one line. IME composition was not exercised.
- **Swift:** `NSTextField` draws the mixed line and reports it to accessibility. IME composition was not exercised.
- **Tauri wry, Tauri CEF:** Canvas 2D text in the webview draws the mixed line. DOM text and IME composition were not exercised.
- **Expo:** Native `Text` draws the mixed line. IME composition was not exercised.
- **Native Shell:** Native text draws the mixed line. IME composition was not exercised.

### Large text sizes

- **Rune:** `Cx::system_text_scale()` follows the iOS content size category; the app applies it through the kit’s text scale. Mac: The kit has its own text scale; no system setting found for macOS.
- **Swift:** Dynamic Type through system text styles and `dynamicTypeSize`.
- **Tauri wry:** Web text does not follow Dynamic Type by itself and no Tauri 3 way was found; the app scales its own type. Settles it: Change the text size on an iPhone running a Tauri iOS build.
- **Tauri CEF:** Desktop only; the page zooms, no system text-size hook was found. Settles it: Change the macOS text size with the app open.
- **Expo:** React Native `Text` follows Dynamic Type through `allowFontScaling`, on by default.
- **Native Shell:** `fontScale()` is reactive and follows Dynamic Type; every text that allows scaling grows.

### PDF and Quick Look

- **Rune:** No PDF view: `objc2-pdf-kit` renders the page to an image Rune shows (about 50 lines). Quick Look’s panel is built in (`Tx::quick_look_path`), not run.
- **Swift:** PDFKit and `QLThumbnailGenerator`.
- **Tauri wry, Tauri CEF:** PDF: the built-in viewer is enabled and `pdf.js` renders the page. Quick Look needs Rust: a thumbnail through objc2 (47 lines).
- **Expo:** PDF through `react-native-webview`; Quick Look through a local Swift module (about 10 lines).
- **Native Shell:** The web view refused a data URL of a PDF. PDFKit and Quick Look are bound in an `ext/` Rust module. iPhone: Quick Look proven; PDF page rendering bound for macOS only.

### Liquid Glass

- **Rune:** `system_material(Glass)` on sidebar, toolbar and controls band. A material shows only what is behind the window, so in-window floating panels are a frosted fill. iPhone: bridge: the stack has no system glass there (anomalyco/rune#11971); a UIKit glass view of your own was not tried.
- **Swift:** System glass on sidebar, toolbar and tab bar; `GlassEffectContainer` for own surfaces.
- **Tauri wry:** Tauri’s own `liquidGlassRegular` window effect behind a transparent page. Window level: in-page panels are CSS glass.
- **Tauri CEF:** No system material behind the page: the windowed CEF webview is opaque (seen in the arm), so the glass there is a CSS tint and blur. A native glass view of your own above the page was not tried. Settles it: Add an NSGlassEffectView over the webview in a CEF probe.
- **Expo:** `NativeTabs` and native headers are system glass; `expo-glass-effect` for own panels. The system glass cannot be switched off.
- **Native Shell:** `glassEffect` mounts `NSGlassEffectView` on macOS and `UIVisualEffectView` on the iPhone, per element.

### Shared-element transitions

- **Rune:** `El::matched` moves the grid cell into the viewer on one spring; seen headless. Display-rate and interruption were not measured.
- **Swift:** `matchedGeometryEffect` on the Mac, the zoom navigation transition on the iPhone.
- **Tauri wry, Tauri CEF:** motion `layoutId` shared element in the DOM.
- **Expo:** reanimated 4.8.1 `sharedTransitionTag`, ahead of the SDK’s pinned 4.7.1.
- **Native Shell:** `sharedElement` with `sharedTransition` flies the grid thumbnail into the viewer and back, on one spring. Seen in `nsh test --trace`, not on a screen.

### basalt token reach

- **Rune:** Every control is drawn by Rune or its kit, so tokens reach them all; T4 glass is own-drawn.
- **Swift:** Tokens reach own views; the system search field and the iPhone tab bar stay glass when solid is chosen (T4 blocked).
- **Tauri wry, Tauri CEF:** CSS variables reach the whole page; system menus and dialogs keep the system look.
- **Expo:** Uniwind themes reach own views; the native tab bar and headers stay system glass (T4 blocked).
- **Native Shell:** Tokens reach own and drawn views; the system tab bar and header button stay glass on the iPhone.

### Share sheet

- **Rune:** `Tx::share` opened the system popover. Locked console: the sheet could not be seen or answered.
- **Swift:** `NSSharingService` lists AirDrop, Messages, Notes, Freeform for the file, and `NSSharingServicePicker` opened its popover. Locked console: the sheet could not be seen or answered.
- **Tauri wry, Tauri CEF:** No core API or first-party desktop plugin: `NSSharingService` and `NSSharingServicePicker` through objc2 list the services and open the picker popover. Locked console: the sheet could not be seen or answered.
- **Expo:** First-party `expo-sharing`: the sheet is up in the simulator screenshot.
- **Native Shell:** First-party module `nsh-extra` Share: sheet seen in the iPhone simulator. The file must lie in a path the app’s capabilities grant. Mac: Share.show stayed open; the sheet could not be seen behind the locked console.

### Several windows

- **Rune:** `Tx::open_shared_window`: three windows. iPhone: not possible as desktop windows. Listed by AppKit, not seen on the locked screen.
- **Swift:** Three windows; SwiftUI `WindowGroup` and `openWindow`. Listed by AppKit, not seen on the locked screen.
- **Tauri wry, Tauri CEF:** Core window API: three windows.
- **Expo:** An iPhone has no desktop windows, which is what rules it out; iPad multi-window was not looked at.
- **Native Shell:** `Window.open` from `nsh/desktop`: three windows. iPhone: not possible as desktop windows.

### Menu bar item

- **Rune:** `rune::Tray`, built with a title and menu. Frame reported; not seen on the locked screen.
- **Swift:** `NSStatusItem` or `MenuBarExtra`. Frame reported; not seen on the locked screen.
- **Tauri wry, Tauri CEF:** Core tray behind the `tray-icon` feature.
- **Expo:** An iPhone has no menu bar, which is what rules it out.
- **Native Shell:** `Tray.set` from `nsh/desktop`.

### Menus, context menus, shortcuts

- **Rune:** Native menu items with key equivalents. The context menu in the lab is the kit’s drawn one; `El::system_context_menu` exists.
- **Swift:** System menus, `keyboardShortcut` and `contextMenu`.
- **Tauri wry, Tauri CEF:** Native app menu with shortcuts in core; the lab’s context menu is drawn in the DOM, core has `popup` for a native one (not used).
- **Expo:** `ActionSheetIOS` in the lab; `@expo/ui` `ContextMenu` did not open over a list cell in two attempts. Hardware keys needed the arm’s own Swift.
- **Native Shell:** Native menu items with shortcuts, `Menu.popup` on the Mac, `ContextMenu` on the iPhone, `GlobalShortcut`.

### Drag and drop with other apps

- **Rune:** `El::on_drop_files` and `on_drop_text` take drags in; `drag_out` drags files out.
- **Swift:** `dropDestination` and `draggable` with `Transferable`.
- **Tauri wry, Tauri CEF:** Dragging in is a window event in the runtime (`DragDropEvent`). Dragging files out needs a community plugin (`tauri-plugin-dragout`, documented for Tauri 2) or own native code.
- **Expo:** No Expo package covers drag and drop between apps; it takes an own native module. Inferred from the SDK index.
- **Native Shell:** `onFileDrop` takes files in on the desktops; dragging files out to other apps was not found. Settles it: Drag a file out of a probe window.

### Notifications

- **Rune:** First-party crate `rune-notify` (macOS, iOS, Windows, Linux, Android, web).
- **Swift:** `UNUserNotificationCenter`.
- **Tauri wry, Tauri CEF:** Official plugin `tauri-plugin-notification`; a Tauri 3 alpha release was not confirmed.
- **Expo:** First-party `expo-notifications`.
- **Native Shell:** `nsh` core has a Notifications API; push through `nsh-extra`.

### Widgets

- **Rune:** All by hand: your own Swift widget target, embedded and signed by your own build steps. No help from the stack; not tried.
- **Swift:** Built in: WidgetKit, a target in the same project.
- **Tauri wry:** All by hand: your own Swift widget target, added to the generated Xcode project (iOS) or embedded and signed yourself (Mac); community plugin `tauri-plugin-widgets`.
- **Tauri CEF:** All by hand: your own Swift widget target, embedded in the Mac bundle and signed yourself. CEF has no iOS.
- **Expo:** Built in: first-party `expo-widgets`.
- **Native Shell:** Packager support: the extension is your own Swift; `ios.extensions`/`macos.extensions` lists it and nsh copies and signs it.

### Live Activities

- **Rune:** All by hand: your own Swift extension plus Swift code in the app to start the activity (ActivityKit is Swift only), embedded and signed by your own build steps. No help from the stack; not tried.
- **Swift:** Built in: ActivityKit with a widget extension.
- **Tauri wry:** All by hand: your own Swift widget extension in the generated Xcode project; community plugin `tauri-plugin-live-activity` (Tauri 2).
- **Tauri CEF:** CEF does not run on iOS, where Live Activities start.
- **Expo:** Built in: first-party `expo-widgets` covers Live Activities.
- **Native Shell:** Packager support: the extension is your own Swift, listed under `ios.extensions`; nsh copies and signs it.

### App Intents and Shortcuts

- **Rune:** No App Intents support in the pinned source. Intents are Swift types the build tools must see, so it would take a Swift target. Settles it: Try a Swift App Intent in a Rune iOS bundle.
- **Swift:** App Intents.
- **Tauri wry:** No plugin found; App Intents are Swift, so own native code in the generated Xcode project is expected. Settles it: Add one intent to a generated Tauri iOS project.
- **Tauri CEF:** Desktop only; no plugin found, own Swift in the bundle is expected. Settles it: Add one intent to a CEF Mac bundle.
- **Expo:** First-party `expo-app-intents`, marked alpha; intents are declared in inline Swift.
- **Native Shell:** No App Intents support found in the pinned source; `ext/` is Rust and app extensions are prebuilt. Settles it: Try a Swift App Intent in an nsh iOS package.

### Background work

- **Rune:** `App::keep_running`, `App::windowless` and `set_login_item` on the desktop. iPhone: No BGTaskScheduler binding found; own objc2 code.
- **Swift:** `BGTaskScheduler` on iOS, `SMAppService` on macOS.
- **Tauri wry:** Official `tauri-plugin-autostart` for launch at login; iOS background tasks need own Swift or a community plugin.
- **Tauri CEF:** Official `tauri-plugin-autostart` for launch at login; the process can stay resident. No iOS.
- **Expo:** First-party `expo-background-task` with `expo-task-manager`.
- **Native Shell:** `Application.setLaunchAtLogin` and a resident app on the desktop. iPhone: No background task API found.

### Keychain

- **Rune:** `rune::credentials`: written to the Keychain, read back and deleted.
- **Swift:** Security framework: add, read, delete.
- **Tauri wry, Tauri CEF:** `security-framework` crate, 14 lines.
- **Expo:** First-party `expo-secure-store`.
- **Native Shell:** No keychain module: `security-framework` in the `ext/` Rust module, about 12 lines, seen on Mac and simulator.

### File access

- **Rune:** System open and save panels, iOS document pickers and security-scoped URLs.
- **Swift:** `fileImporter`, `fileExporter` and security-scoped bookmarks.
- **Tauri wry, Tauri CEF:** Official `tauri-plugin-dialog`; security-scoped bookmarks were not researched.
- **Expo:** First-party `expo-document-picker` and `expo-file-system`; bookmarks not settled.
- **Native Shell:** `Picker.pickFiles` (document picker or open panel); capability-scoped file system. Copies on iOS.

### Deep links

- **Rune:** `App::on_open_url` received the URL.
- **Swift:** `onOpenURL` / AppKit URL event received the URL.
- **Tauri wry, Tauri CEF:** Core `RunEvent::Opened`; scheme in Info.plist.
- **Expo:** `scheme` in app.json and `expo-linking`. The app opened its own URL; an outside open shows a system prompt.
- **Native Shell:** `UrlScheme.on("open")`, scheme in nsh.json. iPhone: Not probed.

### Haptics

- **Rune:** Semantic `Haptic` values mapped onto UIKit feedback generators.
- **Swift:** `sensoryFeedback`.
- **Tauri wry:** Official `tauri-plugin-haptics` (iOS, Android). Mac: No plugin: `NSHapticFeedbackManager` by hand.
- **Tauri CEF:** No plugin for the desktop: `NSHapticFeedbackManager` through objc2 by hand. CEF has no iOS.
- **Expo:** First-party `expo-haptics`.
- **Native Shell:** `Haptics` from `nsh/mobile` (iOS, Android, macOS).

### Camera

- **Rune:** `Camera` in `rune-media-av` (AVCaptureSession, getUserMedia), added in December 2026.
- **Swift:** AVFoundation.
- **Tauri wry:** No official plugin for capture (the barcode scanner reads codes only); `getUserMedia` in the webview was not tried. Settles it: Run getUserMedia in a signed build.
- **Tauri CEF:** `getUserMedia` in CEF was not tried. Settles it: Run getUserMedia in a signed build.
- **Expo:** First-party `expo-camera`.
- **Native Shell:** `nsh-extra` Camera. Mac: The module’s Apple camera source is for iOS.

### In-app purchase

- **Rune:** No StoreKit binding in the pinned source; own objc2 or Swift code.
- **Swift:** StoreKit 2.
- **Tauri wry:** Community `tauri-plugin-iap`; no official plugin.
- **Tauri CEF:** Community `tauri-plugin-iap`; no official plugin. Its CEF support was not checked.
- **Expo:** No first-party package in SDK 58; `react-native-iap` or `expo-iap`.
- **Native Shell:** No purchase module found in the pinned source; it would be own native code. Settles it: Bind one StoreKit call in ext/.

### Cost of binding a missing API

- **Rune:** Rust only, through `objc2` crates: PDFKit about 50 lines. A cargo rebuild.
- **Swift:** Nothing to bind: the app calls Apple’s frameworks.
- **Tauri wry:** Rust through `objc2` or a crate (share sheet about 60 lines, keychain 14, Quick Look 47) plus a command to JavaScript. A cargo rebuild.
- **Tauri CEF:** Same Rust code as wry: share sheet about 60 lines, keychain 14, Quick Look 47.
- **Expo:** A local Swift module (71 lines of Swift for the whole probe module, plus TypeScript types and a podspec). A new native module needs prebuild and an Xcode build.
- **Native Shell:** An `ext/` Rust module called from TSX (about 250 lines for five bindings and the proof plumbing). A Rust rebuild of the host.

### Other platforms

- **Rune:** macOS, iOS, Android, Windows, Linux, web.
- **Swift:** Apple platforms only: SwiftUI and AppKit exist nowhere else.
- **Tauri wry:** macOS, Windows, Linux, iOS, Android. No web target.
- **Tauri CEF:** macOS, Windows and Linux only: no iOS, Android or web.
- **Expo:** iOS, Android, web and tvOS. Expo has no Windows or Linux target; React Native ports outside Expo were not looked at.
- **Native Shell:** iOS, Android, macOS, Windows, Linux, web and a terminal UI.

### Entitlements and privacy strings

- **Rune:** The bundle script takes `--entitlements`, `--info-plist` and `--privacy-manifest` files you write.
- **Swift:** Set in the project file and capabilities.
- **Tauri wry, Tauri CEF:** `Info.plist` is merged and entitlements are set in `tauri.conf.json`.
- **Expo:** app.json `ios.entitlements` and `infoPlist`, and config plugins, applied at prebuild.
- **Native Shell:** `ios.entitlements` and `infoPlist` in nsh.json.
