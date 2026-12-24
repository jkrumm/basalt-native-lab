# Spike: Rune

Plan row `nl-spike-rune`. The probe this describes (the `rune-hello-*` targets and `arms/rune/hello`'s themes and view walk) was replaced by the
arm's floor twin in the shell row; its code is at commit `5b65a28`, the arm's targets are in `mk/rune.mk`.

One pinned dev rev, a hello on the Mac and the iPhone, headless runs, a theme pick, and what Rune can do per SPEC item. Written 2026-12-21 on the dev host (macOS 26.7, Xcode 27.1, Rust 1.99.1).

## Pin

| What | Value |
|-|-|
| Rune | `ff611433f2dd67b660a38bca3655eb675038581e` (tip of `dev` on 2026-12-21, "perf(diff): short-circuit outer-absent word diffs ...") |
| Pinned in | `arms/rune/Cargo.toml` (`[workspace.dependencies]`, one URL and one rev for `rune` and `rune-kit-core`) |
| Toolchain | Rust 1.99.1 (`arms/rune/rust-toolchain.toml`, Rune's own pin), targets `aarch64-apple-darwin` and `aarch64-apple-ios` |
| Fallback revs | not needed: the tip built on the first try, no fast-forward rev before it was tried |
| Moves | only in a row that names the bump |

`cargo build` of the hello pulls Rune from git with no `[patch]` entries, as its README promises. objc2 0.6.5, objc2-app-kit 0.3.2 and objc2-foundation 0.3.2 are pinned exactly for the view walk.

## What ran

| Step | Result |
|-|-|
| Mac hello, debug and release (`features = ["tooling"]`) | builds; `cargo test -p hello`: 3 passed |
| `--snap`, `--tree`, `--script` on the release binary | each writes its file (`make rune-headless`) |
| Four theme sets | four distinct text colours (below) |
| View walk after the first frames | finds `NSGlassEffectView` (below) |
| iPhone hello | builds, signs and installs: `devicectl device info apps` lists `com.jkrumm.basaltlab.rune.hello` once; launch not tried (the phone was locked) |

### Headless

```
B=arms/rune/target/release/hello
$B --scene dark --tree dark.tree.json        # elements, rects, colours, a11y tree
$B --scene dark --snap dark.png
$B --script arms/rune/hello/scripts/click.json --tree after.json   # two taps: "Clicks: 2"
```

Text colour of the element keyed `title`, per scene:

| Scene | `color` |
|-|-|
| light | `#1c1c1eff` |
| dark | `#f2f2f7ff` |
| light-contrast | `#000000ff` |
| dark-contrast | `#ffffffff` |

```
for s in light dark light-contrast dark-contrast; do
  jq -r '.. | objects | select(.key=="title" and .color) | .color' arms/rune/target/headless/$s.tree.json
done | sort -u | wc -l        # 4
```

A scene pins the combination. The live path is the same code: the view reads `KitEnv::of(cx)` (`dark`, `increased_contrast`) when no scene pins one, and a unit test drives `Runtime::set_system_increased_contrast` and the system appearance through all four (`cargo test -p hello`). Headless runs report `dark_system: true` by default.

### Theme sets

Four hand-written Theme JSON files in `arms/rune/hello/themes/` (`Theme::from_json`, one appearance section each, `blend` srgb over `bg`). Contrast is in the JSON, one set per combination, picked in Rust by the (dark, increased_contrast) pair. Result row: **four combinations differ**.

### The view walk and Liquid Glass

After the first frames the hello walks `NSApplication.windows` and each window's `contentView` with objc2 and prints class names (`HELLO_FRONT=1` lifts the window to the floating level first, see below). Excerpt of a run on the dev host, window unoccluded:

```
view-walk at t=1.57s, frame 20
window 0 NSKVONotifying_RuneWindow visible=true occlusion=NSWindowOcclusionState(8194) key=true
RuneView
  RuneMaterialHost
    NSKVONotifying_NSGlassEffectView
      _TtCE6AppKitCSo17NSGlassEffectViewP33_92F0BB6107B916AA04C9A991F505A16417ContentHolderView
      _TtGC6AppKit18_NSCoreHostingViewVES_CSo17NSGlassEffectViewP10$191995ac88RootView_
frame NSKVONotifying_NSThemeFrame
  RuneView
    RuneMaterialHost
      NSKVONotifying_NSGlassEffectView
        _TtCE6AppKitCSo17NSGlassEffectViewP33_92F0BB6107B916AA04C9A991F505A16417ContentHolderView
        _TtGC6AppKit18_NSCoreHostingViewVES_CSo17NSGlassEffectViewP10$191995ac88RootView_
  NSTitlebarContainerView
```

`NSGlassEffectView` is found, under `RuneView > RuneMaterialHost`, with AppKit's content-holder and hosting views inside it. It prints twice because the walk lists the content view and then the frame view that holds it. Result row: **NSGlassEffectView found**; SH8 and T4 can use it on the Mac.

What the finding needed:

- `El::system_material(SystemMaterial::Glass)` mounts the view only in a **transparent window** (`App::transparent(true)`); in an opaque window the element draws its fallback fill and no native view exists (`crates/rune-shell/src/system_material/mod.rs`, `cpu_material_update`). Without it the walk printed only `RuneView` and the title bar views.
- The view walk needs the window **unoccluded**. On the dev host other apps' windows cover the screen: `occlusionState` was `8192` (no visible bit), Rune throttled frames to one every two seconds and showed no glass. Lifting the window to the floating level (`setLevel(3)`, `orderFrontRegardless`) gave `8194`. This is the session check PROTOCOL.md section 1 calls for: a measuring lane needs an unoccluded window, an agent run is not guaranteed one.
- A static scene stops calling `poll`; the probe re-arms itself with `Tx::wake_after`.
- `activateIgnoringOtherApps` stalled the main thread here; the floating level did not.

### iPhone

`make rune-hello-ios` (`scripts/rune-ios.sh install`, inside the Apple slot) did it on the first run, with Rune's own `scripts/ios-app` and a development profile:

1. A throwaway xcodegen project (`arms/rune/hello/ios/`, one SwiftUI stub target with the hello's bundle id) is built by `xcodebuild -allowProvisioningUpdates` with the team's App Store Connect key. That registers the App ID and fetches a development profile; `embedded.mobileprovision` and the signing identity are read out of the built stub.
2. `scripts/ios-app --manifest-path arms/rune/Cargo.toml -p hello --target device --release --sign <identity> --provisioning-profile <profile> --entitlements <from the profile>` builds `aarch64-apple-ios`, writes the `Info.plist` (120 Hz key, scene delegate `RuneIosSceneDelegate`, deployment target 15.0) and signs.
3. `xcrun devicectl device install app`.

The bundle is 55 MiB (executable 54 MiB, release without LTO and 16 codegen units: that run was told `CARGO_PROFILE_RELEASE_LTO=off` to save time, a measured build uses the workspace profile). The cold device build took 40 min under the slot at load 25 to 30. The device and the signing credentials resolve at run time through `scripts/lab-device.sh` (`device_id`, `paid_signing_setup`); the team, key and device id never reach a tracked file. Result row: no row of the "iPhone hello fails twice" kind came true, so `rune-ios` stays `todo` in PARITY.

Not shown: the hello drawing on the phone. `devicectl device process launch` answered `Locked`; the rune-ios shell row launches it under XCUITest.

## Findings for the rows after this one

- **Build cost.** A cold Mac build of the hello took about 35 min (debug) and 50 min (release, thin LTO) on a host at load 20 to 30. Those two times were taken through `taskpolicy -b`, which pins a build to the four efficiency cores, so they measure the efficiency cores only. The Tauri build ran with `taskpolicy -c utility` after `3cc8f63`; it now runs at default priority, like the Rune compiles, which `554fcf6` moved to normal priority with no taskpolicy. Those run the Rune compiles at normal priority, with no taskpolicy. One cold `make rune-hello-mac` after the change (release, `tooling` on, 59 crates compiled) finished in 12 min 06 s at load 21 to 30. One run, not an A/B: the load was similar, the old times came from an earlier day. The default slot limit of 30 min killed the first run; `project.yaml` now sets `slots.run: 3h`. Warm rebuilds of the hello crate take 30 s to 15 min depending on load and link. A build with the `tooling` feature and one without are different artifacts: do not mix them in a measured run.
- **Debug binary 220 MB, release 44 MB** (hello, thin LTO, tooling on).
- **Rune's bundler** (`scripts/ios-app`) lives in the Rune repo, not in the crate: `scripts/rune-ios.sh src` clones it at the pinned rev into `arms/rune/.rune-src` (ignored by git). It runs cargo from the repo root, so the script exports the pinned toolchain by hand.
- **No `rust-toolchain.toml` effect from outside `arms/rune`**: any other directory builds with the host default (1.97.1), which has no iOS target.
- `make rune-hello-mac`, `rune-headless`, `rune-test`, `rune-hello-ios` (mk/rune.mk) and `scripts/doctor.d/rune.sh` carry the commands above.

## Per SPEC item

Each line is one item. The verdict is `can` (Rune has an API or component, native-backed or not), `own-drawn` (the system control exists but Rune offers only a drawn component or app code) or `not possible`; the basis is `[ran]` (exercised here) or `[read]` (the API found in the rev's source, paths relative to a checkout at the pin, not run). No item reached `not possible`, and none had two failed tries: nothing was attempted twice. A later row that finds a `[read]` item false marks it in `spec/PARITY.md` with the Rune issue and moves on.

The row's acceptance says 40 items; the IDs it lists (SH1-SH8, P1-P6, B1-B7, R1-R6, T1-T6) are 33, and each has one line below.

SH1 own-drawn (Mac, iPhone) [read]. System part: an NSSplitViewController source list on Mac, a UITabBar on iPhone; Rune bridges neither. Rune: Sidebar and SplitView (crates/rune-kit-core/src/shell/sidebar.rs, split.rs), SegmentedControl::as_tabs (controls/segmented.rs) and TabStrip (shell/tab_strip.rs). The sidebar can sit on SystemMaterial::Sidebar.
SH2 own-drawn (Mac, iPhone) [read]. System part: NSToolbar with an NSSearchToolbarItem, UINavigationBar with a UISearchController; Rune has neither. Rune: Toolbar (shell/toolbar.rs, material(SystemMaterial)), TextInput with InputMode::Search, NavigationStack (shell/navigation_stack.rs), Tx::set_color_scheme for the scheme toggle.
SH3 can (Mac) [read]. Tray::new(TraySpec, on_event) with set_title and TrayItem::Action/Separator (crates/rune-shell/src/tray/handle.rs, tray.rs): a real NSStatusItem; counts go through set_title or set_menu. Main thread only.
SH4 can (Mac) [read]. MenuItem::new(..).menu("File").key_equivalent(Shortcut) and App::menu_item (crates/rune-host/src/app/menu/items.rs, app/menu.rs): native NSMenu items with key equivalents, enable and check state included.
SH5 own-drawn (iPhone) [read]. System part: UISheetPresentationController, not bridged. Rune: Sheet with SheetDetent::{Medium, Large} and on_detent (crates/rune-kit-core/src/overlays/sheet.rs, crates/rune-headless/src/sheet.rs). Two detents, no custom heights.
SH6 can [read]. Spring::from_response(0.35, 0.85) (crates/rune-motion/src/spring.rs), applied with El::motion; a port of SwiftUI's response and damping fraction.
SH7 can [read]. El::matched(id), matched_motion, matched_in_place (crates/rune-el/src/el/motion.rs, demo examples/matched). The old element must leave the tree in the commit the new one mounts. Not tried from a virtualized grid cell.
SH8 can (Mac) [ran], own-drawn (iPhone) [read]. Mac: El::system_material(SystemMaterial::Glass) mounts a real NSGlassEffectView under the drawn layer, in a transparent window only (App::transparent(true)); proven by the hello's view walk below. It is a per-element underlay, not an NSToolbar or sidebar glass, capped at 4 per window (App::max_native_materials). iPhone: no UIVisualEffectView or UIGlassEffect in the crates; SystemMaterial draws its fallback and El::backdrop_blur blurs only Rune's own content.
P1 can [read; the 10,000-row list ran]. El::virtual_grid(count, cell_size, key, build) (crates/rune-el/src/el/virtual_rows/builders.rs); columns follow the width unless virtual_grid_cols fixes them. The hello ran a 10,000-row virtual_rows list.
P2 can [read]. ImageZoom, Preview, Stage with pinch via Stage::magnify and El::on_magnify, double-click to detail (crates/rune-kit-core/src/image_zoom/). Open: whether 1:1 means pixels or points, and whether a touch double tap reaches clicks == 2.
P3 can [read]. No filmstrip component: El::virtual_cols, Tx::scroll_into_view, scroll_snap_type/on_scroll_snap (crates/rune-el/src/el/virtual_rows/builders.rs, el/tx/scroll.rs, el/scroll/snap.rs); the scrub and follow are app wiring.
P4 can (Mac) [read], can with a caveat (iPhone) [read]. Mac: El::on_key (crates/rune-el/src/el/focus.rs). iPhone has no on_swipe for paging: a snap-scrolling virtual_cols pager or a horizontal El::on_drag.
P5 can [read]. Tx::mods() inside on_press for shift and command (crates/rune-el/src/el/tx/keys.rs); El::on_long_press enters the select mode on iPhone (el/handlers/long_press.rs). The state is ours.
P6 can [read]. DescriptionList and Link (crates/rune-kit-core/src/containers/description_list.rs, controls/link.rs), Tx::open_url for http, https and mailto only.
B1 can [read]. One col().scroll(ScrollSpec) per column with virtual_rows (crates/rune-el/src/el/virtual_rows/builders.rs).
B2 own-drawn (between columns) [read], can (within a column and by keyboard) [read]. SortableList and SortableGroup lay their groups in one vertical column under one viewport, with a keyboard lift-move-drop (crates/rune-kit-core/src/sortable/list.rs, keyboard.rs). Four side-by-side scrolling columns need our own drag, hit test and edge auto-scroll on El::on_drag / on_long_press_drag.
B3 can [read]. TextInput over TextEdit with Preedit clauses (crates/rune-kit-core/src/controls/text_input, crates/rune-edit/src/ime.rs); NSTextInputClient on macOS (crates/rune-window/src/macos/view_ime.rs), UITextInput on iOS (crates/rune/src/platform/ios/text/). Japanese kana to kanji is documented, not tried.
B4 can [read]. Drawn components: Dialog with Combobox/PopupList and fuzzy search (crates/rune-kit-core/src/overlays/combobox.rs, search.rs) on Mac, Sheet with TextInput on iPhone; Cmd-K through MenuItem::key_equivalent or El::on_key.
B5 can (native on both) [read]. Mac: Tx::popup_menu(PopupMenu, anchor, on_pick) as a native NSMenu with submenus and destructive items (crates/rune-el/src/popup_menu/). iPhone: El::system_context_menu with a real UIContextMenuInteraction (crates/rune-el/src/el/handlers/system_context_menu.rs).
B6 can (text), the board's stack is ours [read]. TextEdit::undo and redo (crates/rune-edit/src/history/edit.rs); no framework undo stack for app data, so the board's lives in the core; the shortcuts come from key_equivalent or on_key.
B7 can [read]. Not a Rune matter: state is plain S, handlers call the core.
R1 can [read]. Markdown::new(src).build(&kit) over rune-markdown, CommonMark and GFM tables, windowed per block (crates/rune-kit-core/src/markdown.rs, crates/rune-markdown).
R2 can [read]. rune_highlights::Lang knows rust, ts and tsx; the kit feature syntax is on by default and Markdown colours the fences (crates/rune-highlights/src/langs.rs, markdown/builder.rs).
R3 can (Mac) [read], can with a caveat (iPhone) [read]. LineChart with series, range, format, hovered, on_hover (crates/rune-kit-core/src/chart/line.rs): Rune's own chart, not a third-party library. Touch never starts hover (crates/rune-runtime/src/runtime/input/touch.rs), so the iPhone readout needs El::on_drag feeding hovered.
R4 can [read]. Markdown::selectable(true), one selection across paragraphs including unmounted blocks (crates/rune-kit-core/src/markdown/builder.rs).
R5 can [read]. FindBar over TextInput with InputMode::Search, Markdown::find returning byte ranges, Markdown::highlights (crates/rune-kit-core/src/controls/find_bar.rs, markdown/find.rs). Next and previous scrolling is app code.
R6 own-drawn [read]. No TOC component: extract headings with rune_markdown::Parser, draw the list, jump with Tx::scroll_into_view_in by the top-level block key b{index} (crates/rune-kit-core/src/markdown.rs, crates/rune-el/src/el/tx/scroll.rs). Jumping to a windowed-out block is not tried.
T1 can (Mac) [read], can with a caveat (iPhone) [read]. ColorScheme::{System, Light, Dark} and Tx::set_color_scheme set NSWindow.appearance (crates/rune-el/src/window/color_scheme.rs, el/tx/window.rs); no iOS overrideUserInterfaceStyle, so iPhone drives KitEnv from app state. The hello pins a combination the same way (scenes).
T2 can [ran]. Cx::system_increased_contrast and KitEnv::of(cx).increased_contrast; the hello's unit test sets Runtime::set_system_increased_contrast and system dark and gets all four sets (arms/rune/hello). On/off/follow is a three-way choice inside the KitTheme closure.
T3 can [read]. tok::accent(i, dark) has 6 Rune presets (crates/rune-core/src/tok.rs); our presets go into Kit::from_palette(PaletteSeed{bg, fg, accent}) and a rebuilt KitTheme (crates/rune-kit-core/src/tokens/palette.rs, theme.rs).
T4 can (Mac) [read], own-drawn (iPhone) [read]. Glass or solid is a material against a plain fill (Toolbar::material, El::system_material); iPhone only has backdrop_blur, as SH8.
T5 can, app-defined [read]. No density token: ControlSize::{Mini, Small, Regular} and Kit::with_text_scale (crates/rune-kit-core/src/tokens/text_scale.rs, metrics.rs) chosen in the KitTheme build.
T6 can [read]. Palette and Type are plain structs with public fields (crates/rune-kit-core/src/tokens/kit.rs); the preview panel draws the swatches and the scale itself.

Cross-cutting:

- Rune bridges none of NSToolbar, NSSplitViewController, UITabBar, UINavigationBar or UISheetPresentationController. Sidebar, toolbar, navigation bar, tab strip and sheet are drawn kit components that read tokens.
- Native in Rune: menus (NSMenu, UIMenuSystem), pop-up and context menus, the status item, IME (NSTextInputClient, UITextInput), accessibility, the iOS edit menu and haptics.
- Glass is native per element on the Mac only; toolbar and sidebar glass is a drawn element over a glass underlay. On the iPhone `SystemMaterial` draws its fallback.
- Touch never starts hover; hover-driven readouts need `El::on_drag` on the iPhone.
- IOS.md lists the magnifier loupe and UITextInteraction as follow-ups; mobile text input is a risk in PLAN.md.
- Rune takes issues only, no pull requests; no issue was needed for this row.
