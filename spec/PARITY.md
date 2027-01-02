# Parity

One section per arm, one line per SPEC item (PROTOCOL.md section 3). Marks: `todo`, `done`, `own-drawn`,
`not possible` (with the upstream issue), `blocked` (two attempts failed; upstream issue), `n/a` (not on that
platform). A row flips only the lines of its own arm's section, in the commit that builds the item, so arms never touch
the same lines.

s10 types `refactor`. On the mini’s screen rune-mac, swift-mac, tauri-cef, tauri-wry and nsh-mac each listed cards for it
and closed the palette on Return; no iPhone arm has run it with this query.

## rune-mac

| Item | Mark | Note |
|-|-|-|
| SH1 | own-drawn | Rune's drawn Sidebar over the sidebar material; no NSSplitViewController |
| SH2 | own-drawn | Rune's drawn Toolbar with a text field and a scheme button; no NSToolbar |
| SH3 | done | NSStatusItem with the counts, Open and Quit (`Tray`) |
| SH4 | done | Native menu items with key equivalents from one table (`app/src/actions.rs`); screen rows add theirs |
| SH5 | n/a | |
| SH6 | own-drawn | One `Spring::from_response(0.35, 0.85)` (`app/src/motion.rs`) on the sidebar selection, screen changes (fade in), sheet detent snaps and card and photo selection; Rune’s drawn controls, so no system selection animation |
| SH7 | done | `El::matched` from the grid cell to the viewer image and back on the same spring, the grid thumbnail standing in until the photo is decoded. The viewer opens from the grid on screen (labdrive s06); the flight itself is seen headless only (`scripts/open-viewer.json`) |
| SH8 | own-drawn | `system_material(Glass)` on the sidebar, toolbar and Theme controls band when glass is on, under a tint of our own: Rune draws no fill on a material element, and bare glass turned the toolbar near black over a dark backdrop. A material shows only what is behind the window, so the palette, menus and find bar take a frosted fill (`backdrop_blur`), not system glass (anomalyco/rune#12047) |
| P1 | done | `virtual_rows` over rows of cells; thumbnails from the core's RGBA entry at cell size, decoded on four workers; the pixels stay on the CPU (`set`), since GPU-only ones never come to rest (anomalyco/rune#11717) |
| P2 | own-drawn | `on_magnify`, scroll and double-click on an own stage between fit and 1:1; the kit's ImageZoom pans on scroll. Pinch not exercised on a trackpad |
| P3 | done | No system filmstrip to use: `virtual_cols` in a horizontal scroll, the current photo in its middle, a drag scrubs |
| P4 | done | The app's `on_key` (also Photo › Previous and Next) |
| P5 | done | Shift ranges, Cmd toggles |
| P6 | done | A side panel (Info, Cmd-I); links open through `Tx::open_url` |
| B1 | done | Four columns of `virtual_rows`, each its own scroll viewport |
| B2 | own-drawn | Rune’s element drag payload and drop targets (the kit’s `sortable` cannot drag between four virtualised lists); Opt-Cmd-arrows |
| B3 | done | Inline `text_input` on double-click or Return (Edit Card Title is Cmd-Return in the menu); kana to kanji as marked text in a headless test, not tried with a live input method |
| B4 | done | Cmd-K overlay over cards and commands with a subsequence scorer (`board.rs`); the core has no search |
| B5 | own-drawn | The kit’s `Menu` at the secondary press with Move to, Duplicate and Delete; no NSMenu |
| B6 | done | Edit > Undo and Redo (Cmd-Z, Shift-Cmd-Z) through the core’s history |
| B7 | done | Every change is one core board operation |
| R1 | done | rune-kit `Markdown` (rune-markdown), one row of a virtual list per top-level block: 50,000 words mount a screenful |
| R2 | done | rune-highlights through the kit's Markdown; mdBook fence attributes are cut to the language. The corpus has no TypeScript fence: checked with a temporary one in a headless snapshot |
| R3 | done | rune-kit `LineChart` with axes and a hover readout |
| R4 | done | Rune's selectable text in one selection group, so a drag spans blocks. Cmd-C is Rune's own; the clipboard was not checked |
| R5 | own-drawn | Own find bar (Rune's text field), count, next and previous (Cmd-G, Shift-Cmd-G); matches highlighted and centred. Bar, count and highlights seen on screen; IME input tried headless only |
| R6 | done | Headings of level 1 to 3 in a side list; a row jumps with `scroll_key_to` |
| T1 | done | Light, dark or system; the window chrome follows (`set_color_scheme`) |
| T2 | done | values follow nl-tok-contrast |
| T3 | done | The default brand and the five shipped presets; the whole Kit is rebuilt from the set |
| T4 | own-drawn | `system_material(Glass)` on the sidebar, toolbar and the Theme controls band; a frosted fill (`backdrop_blur`) on the palette, menus and find bar, since a material blurs only what is behind the window (anomalyco/rune#12047). All solid with glass off |
| T5 | done | Control height and padding of the Kit (`size.ctl-h` or `size.row-h`): buttons, fields, segments and Theme rows; list and card rows keep theirs |
| T6 | done | A swatch and name per colour role of the set on show, then the type scale |
| C1 | done | Estimate badge on the card with the title's inline editor; a drawn column menu button with "Sort by estimate" (a view sort: the core's positions stay) |

## swift-mac

| Item | Mark | Note |
|-|-|-|
| SH1 | done | `NavigationSplitView`; the sidebar cannot collapse |
| SH2 | done | `.searchable` and a scheme toggle; the screen rows filter by its text |
| SH3 | done | `MenuBarExtra` with the two counts, Open and Quit |
| SH4 | done | One table (`LabMac/App/Actions.swift`); screen rows add their actions to it |
| SH5 | n/a | |
| SH6 | done | `Motion.selection` (`LabMac/Motion/`) on the screen changes, the card, grid cell and filmstrip selection and the viewer's open and close; the wiring is checked by labdrive; `motionSpringParams` checks the constants |
| SH7 | done | `matchedGeometryEffect` between the grid cell and the viewer's stage: the frame moves, the photo appears once decoded |
| SH8 | done | With glass on, the sidebar and toolbar keep the system glass over a clear background of ours; the zoom control and the filmstrip are `floatingSurface` in a `GlassEffectContainer`. A snapshot draws no glass, so `labdrive` checks it |
| P1 | done | `LazyVGrid` with adaptive columns; thumbnails from the core at cell size |
| P2 | done | `MagnifyGesture`, scroll (an event monitor, SwiftUI has no scroll-wheel modifier) and double-click; pinch not exercised on a trackpad |
| P3 | done | Lazy row under the viewer; a drag scrubs |
| P4 | done | `.onKeyPress`; also Photo › Previous and Next |
| P5 | done | Shift ranges, Cmd toggles |
| P6 | done | `.inspector` |
| B1 | done | Four `LazyVStack` columns in a horizontal `ScrollView` |
| B2 | done | `draggable` and `dropDestination`; Opt-Cmd-arrows in the Card menu |
| B3 | done | Inline `TextField` on double-click or Return; the system input method handles IME (not tried with kana) |
| B4 | done | Cmd-K overlay over cards and commands, a word-wise subsequence scorer (`Board/Palette.swift`) |
| B5 | done | `contextMenu` with Move to, Duplicate, Delete |
| B6 | done | Edit > Undo and Redo: one `UndoManager` entry per change, replayed through the core’s history |
| B7 | done | Every change is a core board operation |
| R1 | done | Textual 0.5.0 `StructuredText`, one per heading section (cut at level 3 above 2,000 words) in a `LazyVStack` |
| R2 | done | Textual's Prism highlighting in token colors; mdBook fence attributes are cut to the language. The corpus has no TypeScript fence |
| R3 | done | Swift Charts `LineMark` with axes; `chartXSelection` reads out the day under the pointer |
| R4 | done | `.textual.textSelection(.enabled)`; a selection spans the blocks of one section, not two sections |
| R5 | own-drawn | Own find bar (system `TextField`, so IME works), count, next and previous (Cmd-G, Cmd-Shift-G); the match is highlighted and scrolled into view. While marked, a code block is plain wrapped text: Textual 0.5.0's highlighter drops the background |
| R6 | done | Level-1 and level-2 headings in an inspector list; a row jumps with `ScrollViewReader` |
| T1 | done | System, light, dark (`preferredColorScheme`); the toolbar toggle writes the same setting |
| T2 | done | values follow nl-tok-contrast; the override colours the token roles, system controls follow the OS setting |
| T3 | done | Accent presets through `.tint` and the accent roles; the sidebar selection keeps the system accent colour |
| T4 | blocked | Sidebar fill, toolbar background, toolbar button and floating panel go solid; the system search field keeps its glass capsule (no API; Apple has no public issue tracker) |
| T5 | done | Control size, list row height and spacing; the export has no density scalar, so it uses `size.ctl-h` and `size.row-h` |
| T6 | done | Every colour role as a swatch with its name, and the type scale |
| C1 | done | Estimate badge on the card with the title's inline editor; "Sort by estimate" in the column menu (a view sort: the core's positions stay); both also in the Card menu |

## tauri-cef

| Item | Mark | Note |
|-|-|-|
| SH1 | own-drawn | basalt-ui `AppShell` rail in the DOM, no native sidebar |
| SH2 | own-drawn | basalt-ui `AppShell` header in the DOM, no native window toolbar |
| SH3 | done | |
| SH4 | done | |
| SH5 | n/a | |
| SH6 | done | motion/react springs (`lab/spring.ts`) on the selection ring, the viewer and route changes; transforms stop under reduced motion |
| SH7 | done | motion `layoutId` from the grid cell into the viewer stage and back; a step inside the viewer swaps at once |
| SH8 | own-drawn | basalt-ui `AppShell material="glass"` (issue_9436): a CSS tint and blur on the rail and header. No system material: a windowed CEF webview cannot be transparent (Tauri's `transparent` docs; tauri-apps/tauri#15718), so it has only the app's own paint behind it |
| P1 | done | VirtualList, one row per line of squares |
| P2 | done | Pinch (ctrl-wheel in Chromium) and a plain wheel zoom, a drag pans, double click and Cmd-0 toggle 1:1 in device pixels; the zoom layer is drawn through Lightbox renderImage |
| P3 | done | Lightbox strip follows, windowed, and scrubs by drag: pulled like the picture, one photo per thumbnail |
| P4 | done | Arrow keys step in the viewer and in the grid; Up and Down step a row there |
| P5 | done | Shift ranges, Cmd toggles, Cmd-A all |
| P6 | done | PageAside in the grid, an inline panel in the viewer |
| B1 | done | basalt-ui `Board`, windowed columns |
| B2 | done | `Board` drag; card menu and Cmd-Option-Up/Down |
| B3 | done | `KanbanCard` inline rename (`onRename`, `renaming`); the confirming IME Enter does not commit |
| B4 | done | `CommandPalette` `groups`, 20 best cards |
| B5 | own-drawn | `KanbanCard` context menu in the DOM, no native menu |
| B6 | done | the core's history, Cmd-Z and Cmd-Shift-Z |
| B7 | done | every change is a core command |
| R1 | done | basalt-ui Markdown, untrusted; one section per chapter with content-visibility |
| R2 | done | CodeBlock (Shiki); mdBook fence attributes are cut to the language |
| R3 | done | basalt-ui charts Lines with its axis and hover readout |
| R4 | done | The web view's own selection |
| R5 | own-drawn | A find bar in the DOM over the CSS Custom Highlight API, no native find bar; the search waits for an IME commit |
| R6 | done | basalt-ui Toc in a PageAside: chapters and sections |
| T1 | done | setScheme; the Appearance section and theme.scheme (Cmd-Shift-L) |
| T2 | done | data-contrast from a persisted choice and the media query; Off sets data-contrast="off", which undoes a system "more" |
| T3 | done | AppearanceSwitcher accent row and theme.accent.next (Cmd-Shift-A) |
| T4 | own-drawn | Theme › Glass, On or Solid (`AppShell material`); the glass is the CSS one of SH8 |
| T5 | done | AppearanceSwitcher density row and theme.density (Cmd-Shift-D) |
| T6 | done | Roles and type scale from basalt-ui/tokens BASALT |
| C1 | done | `KanbanCard` chip with choices for the estimate; the sort is in each `Board` column menu (`columns[].menu`) |

## tauri-wry

| Item | Mark | Note |
|-|-|-|
| SH1 | own-drawn | basalt-ui `AppShell` rail in the DOM, no native sidebar |
| SH2 | own-drawn | basalt-ui `AppShell` header in the DOM, no native window toolbar |
| SH3 | done | |
| SH4 | done | |
| SH5 | n/a | |
| SH6 | done | motion/react springs (`lab/spring.ts`) on the selection ring, the viewer and route changes; transforms stop under reduced motion |
| SH7 | done | motion `layoutId` from the grid cell into the viewer stage and back; a step inside the viewer swaps at once |
| SH8 | done | Tauri 3 alpha.7's own `liquidGlassRegular` window effect behind a transparent page (no private-API switch), under basalt-ui `AppShell material="glass"` (issue_9436). The page's computed paint is checked in a browser; the composited window was seen on screen with `labdrive snap` in light and dark: the sidebar and header carry the tint, and the text stays legible in both schemes |
| P1 | done | VirtualList, one row per line of squares |
| P2 | done | Pinch (gesturechange in WebKit, not exercised on a trackpad) and a wheel zoom, a drag pans, double click and Cmd-0 toggle 1:1 in device pixels |
| P3 | done | Lightbox strip follows, windowed, and scrubs by drag: pulled like the picture, one photo per thumbnail |
| P4 | done | Arrow keys step in the viewer and in the grid; Up and Down step a row there |
| P5 | done | Shift ranges, Cmd toggles, Cmd-A all |
| P6 | done | PageAside in the grid, an inline panel in the viewer |
| B1 | done | basalt-ui `Board`, windowed columns |
| B2 | done | `Board` drag; card menu and Cmd-Option-Up/Down |
| B3 | done | `KanbanCard` inline rename (`onRename`, `renaming`); the confirming IME Enter does not commit |
| B4 | done | `CommandPalette` `groups`, 20 best cards |
| B5 | own-drawn | `KanbanCard` context menu in the DOM, no native menu |
| B6 | done | the core's history, Cmd-Z and Cmd-Shift-Z |
| B7 | done | every change is a core command |
| R1 | done | basalt-ui Markdown, untrusted; one section per chapter with content-visibility |
| R2 | done | CodeBlock (Shiki); mdBook fence attributes are cut to the language |
| R3 | done | basalt-ui charts Lines with its axis and hover readout |
| R4 | done | The web view's own selection |
| R5 | own-drawn | A find bar in the DOM over the CSS Custom Highlight API, no native find bar; the search waits for an IME commit |
| R6 | done | basalt-ui Toc in a PageAside: chapters and sections |
| T1 | done | setScheme; the Appearance section and theme.scheme (Cmd-Shift-L) |
| T2 | done | data-contrast from a persisted choice and the media query; Off sets data-contrast="off", which undoes a system "more" |
| T3 | done | AppearanceSwitcher accent row and theme.accent.next (Cmd-Shift-A) |
| T4 | done | Theme › Glass, On or Solid (`AppShell material`) |
| T5 | done | AppearanceSwitcher density row and theme.density (Cmd-Shift-D) |
| T6 | done | Roles and type scale from basalt-ui/tokens BASALT |
| C1 | done | `KanbanCard` chip with choices for the estimate; the sort is in each `Board` column menu (`columns[].menu`) |

## rune-ios

| Item | Mark | Note |
|-|-|-|
| SH1 | own-drawn | Drawn tab bar; Rune has no UITabBar (anomalyco/rune#11928) |
| SH2 | own-drawn | Drawn top bar with a text field and a scheme button; no UINavigationBar |
| SH3 | n/a | |
| SH4 | n/a | |
| SH5 | own-drawn | Rune's drawn Sheet, medium and large detents; no UISheetPresentationController (anomalyco/rune#11928) |
| SH6 | own-drawn | The same spring as on the Mac on the tab selection, screen changes, sheet detent snaps and card and photo selection; not exercised on a phone |
| SH7 | done | `El::matched` as on the Mac; checked on a headless phone layout, not exercised on a phone |
| SH8 | own-drawn | Frosted fill (`backdrop_blur`) on the tab bar, top bar, viewer bar and floating Theme controls; no system glass (anomalyco/rune#11971) |
| P1 | done | As rune-mac, 96 pt minimum |
| P2 | own-drawn | As rune-mac: pinch and double-tap. Not exercised on a phone |
| P3 | done | As rune-mac. Touch not exercised on a phone |
| P4 | done | A horizontal drag on the photo steps (`on_drag`; Rune has no paging scroll view). Not exercised on a phone |
| P5 | done | A Select button turns taps into toggles |
| P6 | done | Rune's drawn Sheet (SH5) with author, licence and source links |
| B1 | done | Two columns to a snapped page under a chip row, each a virtual list |
| B2 | own-drawn | Long press lifts a card (Rune’s drag payload); cards, columns and chips take the drop. Played as headless touch events, not on a phone |
| B3 | done | A tap on the selected card opens a `text_input`; Japanese input not exercised on a device |
| B4 | own-drawn | A search sheet (the Search button or Cmd-K) with the same matching |
| B5 | own-drawn | A card lifted and let go in place opens the kit’s `Menu`; Rune’s `system_context_menu` loses the hold to the drag payload. Not exercised on a phone |
| B6 | own-drawn | An Undo and Redo button pair under the board, through the core’s history; no shake |
| B7 | done | Every change is one core board operation |
| R1 | done | rune-kit `Markdown` (rune-markdown), one row of a virtual list per top-level block: 50,000 words mount a screenful |
| R2 | done | rune-highlights through the kit's Markdown; mdBook fence attributes are cut to the language. The corpus has no TypeScript fence: checked with a temporary one in a headless snapshot |
| R3 | done | rune-kit `LineChart` with axes; its hover bands are left off and a finger dragged along the plot picks the day. Checked headless, not on a phone |
| R4 | done | Rune's selectable text in one selection group, so a selection spans blocks. The edit menu and Copy were not checked on a phone |
| R5 | own-drawn | Own find bar (Rune's text field), count, next and previous; matches highlighted and centred. IME input tried headless only |
| R6 | done | Headings of level 1 to 3 in the SH5 sheet; a row jumps with `scroll_key_to` |
| T1 | done | Light, dark or system, resolved by the view; iOS has no override in Rune, so system chrome and the keyboard follow the device |
| T2 | done | values follow nl-tok-contrast |
| T3 | done | As rune-mac |
| T4 | own-drawn | A frosted fill (`backdrop_blur`) or solid on the bars, tabs and the floating Theme controls; no system glass (anomalyco/rune#11971). Not exercised on a phone |
| T5 | done | As rune-mac; the 44 pt buttons keep their height |
| T6 | done | As rune-mac; the preview scrolls under the floating controls |
| C1 | done | Estimate badge on the card with the title's inline editor; a drawn column menu button with "Sort by estimate" (a view sort: the core's positions stay) |

## swift-ios

| Item | Mark | Note |
|-|-|-|
| SH1 | done | `TabView` with the four tabs |
| SH2 | done | A `NavigationStack` per tab with `.searchable` and a scheme toggle; the screen rows filter by its text |
| SH3 | n/a | |
| SH4 | n/a | |
| SH5 | done | System sheets with medium and large detents (`LabPhone/App/DetailSheet.swift`); screen rows open their details in it |
| SH6 | done | `Motion.selection` on the tab, card, grid cell and filmstrip selection and the column chips; pushes and sheets keep the system timing |
| SH7 | done | `matchedTransitionSource` and the zoom navigation transition; back button, edge swipe and swipe down zoom back into the current photo's cell. Seen in the simulator, not on a phone |
| SH8 | done | System Liquid Glass on the tab and navigation bars; the filmstrip bar takes the Theme glass modifier |
| P1 | done | `LazyVGrid` with adaptive columns (minimum 96 pt); thumbnails from the core at cell size |
| P2 | done | `MagnifyGesture` and double tap between fit and 1:1; the photos are at most 1024 px wide, so 1:1 is often below fit. Pinch not exercised on a phone |
| P3 | done | Lazy row under the viewer that follows the current photo; a drag scrubs |
| P4 | done | Paging `ScrollView` with `scrollPosition` |
| P5 | done | A Select toolbar button turns taps into toggles |
| P6 | done | A detail sheet with author, licence and source links |
| B1 | done | Four columns, two to a page (`.scrollTargetBehavior(.paging)`) under a chip row; each a `LazyVStack` |
| B2 | done | `.draggable` and `.dropDestination` on cards, columns and chips; Move to in the context menu |
| B3 | done | A tap on the selected card opens a system `TextField`; Japanese input not exercised |
| B4 | done | A search sheet (Cmd-K or the toolbar) with a subsequence scorer; Return on a hardware keyboard not exercised on a device |
| B5 | done | `.contextMenu` with Move to, Duplicate and Delete |
| B6 | done | `UndoManager`: a toolbar pair and the system shake gesture (the shake not exercised) |
| B7 | done | Every change is one core board operation |
| R1 | done | Textual 0.5.0 `StructuredText`, one per heading section (cut at level 3 above 2,000 words) as rows of a plain `List` (a `LazyVStack` left far jumps blank or short) |
| R2 | done | Textual's Prism highlighting in token colors; mdBook fence attributes are cut to the language. The corpus has no TypeScript fence |
| R3 | done | Swift Charts `LineMark` with axes; `chartXSelection` reads out the day under the finger |
| R4 | done | `.textual.textSelection(.enabled)`; long press and drag, with the system Copy and Share menu. A selection spans the blocks of one section, not two sections |
| R5 | own-drawn | Own find bar (system `TextField`, so IME works), count, next and previous; the navigation search field is the same query. The match is highlighted and scrolled into view. While marked, a code block is plain wrapped text: Textual 0.5.0's highlighter drops the background |
| R6 | done | Level-1 and level-2 headings in a detail sheet; a row jumps with `ScrollViewReader`, repeated eight times 200 ms apart unless a drag ends it |
| T1 | done | Segmented control to `preferredColorScheme`; the toolbar toggle writes the same setting |
| T2 | done | values follow nl-tok-contrast. The on and off overrides reach views that resolve a role through `LabTheme`; system controls and the Board surfaces follow the OS setting |
| T3 | done | Six presets as `.tint` and the accent roles; seen live on the tab bar, toolbar and Board chips in the simulator. The Reader resolves its colors through `LabTheme` too |
| T4 | blocked | Solid makes the navigation bar (`.toolbarBackground`) and the floating settings panel opaque. The tab bar stays Liquid Glass after two placements of `.toolbarBackground`, on the screen and on its `NavigationStack` (iOS 26 simulator); the search field and bar buttons stay glass too. No public issue tracker for SwiftUI |
| T5 | done | `controlSize`, `defaultMinListRowHeight` and spacing from the density scalar |
| T6 | done | A swatch per token role and the type scale samples |
| C1 | done | Estimate badge on the card with the title's inline editor; "Sort by estimate" in the column menu (a view sort: the core's positions stay) |

## expo-ios

| Item | Mark | Note |
|-|-|-|
| SH1 | done | `NativeTabs` from expo-router with SF Symbols |
| SH2 | done | A native stack per tab with `headerSearchBarOptions` and a scheme toggle (`Uniwind.setTheme`); the screen rows filter by its text |
| SH3 | n/a | |
| SH4 | n/a | |
| SH5 | done | The `(sheet)` route group, a `formSheet` with medium and large detents; screen rows open their details in it |
| SH6 | done | `SPRING` (`src/lab/spring.ts`, response 0.35 s, damping fraction 0.85) as reanimated springs on the grid's selection mark and the viewer's double-tap reset; pinch and pan releases have none (a pinch clamps without overshoot, a pan snaps into bounds) |
| SH7 | done | reanimated 4.8.1 `sharedTransitionTag` on the image of the grid cell and of the viewer's current page, each screen in a `SharedTransitionBoundary`: the frame moves and resizes from the cell into the viewer and back to the current photo's cell. Back in the grid the cell shows the whole photo until the spring settles. Seen on the phone, where the opening frame still stretched to the page's height before it fitted; the grid's aspect now sets the target, seen in the simulator only |
| SH8 | done | The tab bar and the native headers are system Liquid Glass through `NativeTabs` and the native stack; the theme tab's floating panel is `GlassView` (`GlassPanel`). The system glass was seen on the iOS 26 simulator in T4 |
| P1 | done | FlashList 2.3.3, columns from the window width (96 pt minimum); thumbnails from the core at cell size through expo-image |
| P2 | own-drawn | Pinch, double tap and pan from react-native-gesture-handler and reanimated; the photos are at most 1024 px wide, so 1:1 is often below fit. Pinch not exercised on a phone |
| P3 | own-drawn | A horizontal FlashList under the viewer: the current photo sits in its middle, a drag scrubs, a tap jumps |
| P4 | done | A paging horizontal FlashList in a full-screen modal |
| P5 | done | A Select header button turns taps into toggles; the title counts them |
| P6 | done | The SH5 sheet with author, licence and source links |
| B1 | done | A paged `ScrollView` with two columns a page; each column is a FlashList |
| B2 | own-drawn | One gesture-handler pan over the board, armed by a long press, with edge scrolling. react-native-sortables 1.10.1 lays out every item of its own container (no FlashList) and drops only into zones across containers |
| B3 | done | An uncontrolled `TextInput` (`defaultValue`), committed on end of editing; kana to kanji checked with the Japanese keyboard on the simulator |
| B4 | done | A search sheet with fuzzysort, word by word; Cmd-K through `lab-port` |
| B5 | own-drawn | `ActionSheetIOS` on a card lifted and let go in place. The `ContextMenu` of @expo/ui 58.2.0 did not open over a card in a FlashList cell in two attempts |
| B6 | done | Header buttons and shake-to-undo over the core’s history |
| B7 | done | Every change is one core call |
| R1 | done | react-native-enriched-markdown 1.2.0 (`flavor="github"`), one chapter per row of a FlashList |
| R2 | done | Its tree-sitter highlighting with the Rust and TypeScript grammars only, in token colors. The corpus has no TypeScript fence: checked with a temporary one on the simulator |
| R3 | done | victory-native 45.0.0 `CartesianChart` and `Line` with axes; a held finger reads out the day |
| R4 | done | Native selectable text with the system Copy menu; a selection spans paragraphs and headings up to the next code block or table, not two chapters |
| R5 | own-drawn | The navigation search field and a bar with count, next and previous; it scrolls near the match (by its place in the chapter), with no highlight: the component takes no ranges |
| R6 | done | The level 1 and 2 headings in a form sheet; a row jumps to the heading (by its place in the chapter, as find does) |
| T1 | done | Light, Dark, System segments to `Uniwind.setTheme`; the header toggle writes the same setting |
| T2 | done | values follow nl-tok-contrast. On, Off, System (iOS Increase Contrast) pick the contrast themes; system controls follow the OS setting |
| T3 | done | Six presets through `Uniwind.updateCSSVariables`; tab bar tint and the navigation theme follow, seen live in the simulator |
| T4 | blocked | The floating panel is `GlassView` or the solid raised surface. The native tab bar and headers stay system glass: `backgroundColor` with `blurEffect` "none" on `NativeTabs` and `headerStyle` on the stack left them glass (iOS 26 simulator). No public issue tracker for UIKit |
| T5 | done | Compact sets `--spacing` to three quarters in all four themes |
| T6 | done | A swatch per colour role with its live value, and the type scale |
| C1 | done | Estimate badge from the core's field, a sheet to set it from the badge, and a column header long press for "Sort by estimate" (a view sort: the core's positions stay) |

## nitro-ios

| Item | Mark | Note |
|-|-|-|
| SH1 | done | `createBottomTabNavigator` of nitro-ui-navigation 0.8.0: the system tab bar with SF Symbols |
| SH2 | done | A stack per tab for the navigation bar. The search field (`UISearchController`) and the scheme button (`UIBarButtonItem`) are the arm's own module: the stack options at 0.8.0 have neither |
| SH3 | n/a | |
| SH4 | n/a | |
| SH5 | done | A `modal` screen with `sheetAllowedDetents` half and full and a grabber; screen rows open their details in it |
| SH6 | todo | |
| SH7 | todo | |
| SH8 | todo | |
| P1 | done | `List` (UICollectionView), one row of 96 pt cells per item; `Image` with an `ImageLoader` over the core’s thumbnails, decoded off the main thread. Seen in the simulator |
| P2 | own-drawn | NitroUI 0.8.0 has no pinch recognizer and its `ScrollView` does not zoom: the arm’s own view (`LabZoom`, a `UIScrollView`) pinches and double-taps between fit and 1:1. Seen in the simulator; most photos are small enough that 1:1 is below fit |
| P3 | done | A horizontal `List` under the viewer keeps the current photo in the middle (`anchorItem`); a drag scrubs and a tap picks, through recognizers on the view around it. Seen in the simulator |
| P4 | own-drawn | No paging on `List` or `ScrollView`: a `PanGestureRecognizer` moves three pages and `animateSpring` settles them. Seen in the simulator |
| P5 | done | A Select header button (the arm’s own `UIBarButtonItem`) turns taps into toggles with a mark on the cell. Seen in the simulator |
| P6 | done | A `modal` screen with detents for title, author, licence and source; `nitro-links` opens a web link. Sheet seen in the simulator, no link opened |
| B1 | done | A horizontal `ScrollView` with one `List` per column, two a page under a chip row. `ScrollView` has no paging at 0.8.0: the arm’s `LabBox` view turns on UIKit’s |
| B2 | done | The system’s drag and drop (`UIDragInteraction`, `UIDropInteraction`) on the arm’s `LabBox` view, onto a card, a column or its chip; NitroUI has pan and long press only. Driven by XCUITest on the simulator |
| B3 | done | `TextInput`; Return and the end of editing commit (the event is `LabBox`’s: `TextInput` has none). Japanese input not tried with a live input method |
| B4 | done | A sheet with `TextInput` and `List` over all cards, matched by fuzzysort in TypeScript; also on Cmd-K. Return picks the first card |
| B5 | done | The system’s context menu (`UIContextMenuInteraction` on `LabBox`) with Move to, Duplicate and Delete |
| B6 | done | The core’s history, with Undo and Redo bar buttons from the arm’s module |
| B7 | done | Every change is one core operation through the module; TypeScript keeps the selection and the open edit only |
| R1 | own-drawn | No Markdown component, and `Text` takes one string: an own UITextView view in the arm's module over marked's tokens, one list row per section (heading levels 1 to 3), so few rows are mounted. Seen in the simulator, not on a phone |
| R2 | own-drawn | Prism 1.30.0 tokens as coloured runs in the own view. Rust seen in the simulator, light and dark; the corpus has no TypeScript fence, a test covers it |
| R3 | own-drawn | No chart library: a Canvas of nitro-ui-tgfx 0.5.0 with grid and month axis; a held finger reads the day, and the reading stays when it lifts. Seen in the simulator |
| R4 | own-drawn | `Text` is not selectable: the own view's system selection. It spans the blocks of one section (heading to heading), not two sections. The Copy menu seen in the simulator |
| R5 | own-drawn | The system search field of the arm's module (an input method composes; kana not tried), an own bar with count and steps, highlights in the own view; the list moves to the hit. Seen in the simulator |
| R6 | done | A `modal` screen with detents and a `List` of the level 1 and 2 headings; `anchorItem` jumps. Seen in the simulator |
| T1 | done | `Appearance.setColorScheme` with light, dark and auto; the bar button writes the same setting. Light and dark seen in the simulator |
| T2 | done | On, off or the system's setting, which the arm's module reads (`Appearance` has none), over the four sets. On and off seen in the simulator; following the system not switched there |
| T3 | done | The default brand and the five presets from the tokens; the tab bar and every screen follow |
| T4 | blocked | The floating Theme controls, the find bar, the navigation bar, its buttons and the search field go solid (the bars through UIKit: NitroUI 0.8.0 has no appearance option). The tab bar stays glass: an opaque `UITabBarAppearance` changed nothing, and `isTranslucent` off fills it only while the screen ends above it, leaving a black strip (iOS 26 simulator). No public issue tracker for UIKit |
| T5 | done | One control height from the set, `size.row-h` when regular and `size.ctl-h` when compact: the arm's buttons and contents rows |
| T6 | done | A swatch and name per colour role of the set on show, then the type scale |
| C1 | todo | |

## nsh-mac

| Item | Mark | Note |
|-|-|-|
| SH1 | own-drawn | nsh's drawn `SplitView` with a tab list; no NSSplitViewController |
| SH2 | own-drawn | nsh's drawn `TitleBar` and `Toolbar` with a text field and a scheme button; no NSToolbar |
| SH3 | done | NSStatusItem with the counts, Open and Quit (`Tray`). Built, not yet seen on screen |
| SH4 | done | Native menu items with key equivalents from one table (`app/actions.ts`); screen rows add theirs |
| SH5 | n/a | |
| SH6 | done | the one spring of `app/motion.ts` (stiffness 322, damping 30.5, mass 1): screens arrive on it, sidebar and card selection recolour on it, a photo’s selection ring springs in. Reduced motion lands motions at once. Headless only, not yet seen on screen |
| SH7 | done | `sharedElement` with `sharedTransition` between the grid cell’s thumbnail and the viewer’s stage, back into the current photo’s cell. Seen in `nsh test --trace`, not yet on screen |
| SH8 | done | `glassEffect` (or the solid fill of T4) on the sidebar, toolbar, viewer bar, filmstrip and Theme controls, never on content. The viewer’s two seen on the mini’s screen (s06) |
| P1 | done | `List` with columns from the width (minimum 140 pt), recycled cells; thumbnails from the core at cell size, visible cells first. Seen on the Mac: seven columns, five beside the info panel, and a fling |
| P2 | done | `Scroll` zoom between fit and 1:1 for pinch and double click, the wheel zooms, a drag pans. Double click seen on the Mac; pinch, wheel zoom and drag pan not exercised |
| P3 | done | A horizontal `List` under the viewer that follows the current photo; a drag scrubs. Both seen on the Mac |
| P4 | done | The arrow keys and Photo › Previous and Next. Arrow keys, Return and Escape seen on the Mac; no menu item chosen |
| P5 | done | Shift ranges, Cmd toggles. Selection by click and arrow keys seen on the Mac; Shift and Cmd clicks in headless tests only |
| P6 | own-drawn | A drawn side panel (Info, Cmd-I) with `Link`s. Seen on the Mac; no link opened |
| B1 | done | One `List` per column of 200. Seen on the mini’s screen |
| B2 | own-drawn | nsh’s drag (`dragValue`, `onDrop`, its own preview). On the mini’s screen: 20 drags between columns (s08) and Opt-Cmd-Right. A drop within a column headless only |
| B3 | done | The platform’s `Input` in place of the title, on a double click or Return (Edit Card Title is Cmd-Return in the menu). Double click, 50 typed characters (s09) and Return seen on the mini’s screen; the Return key that opens it headless only; kana to kanji not tried |
| B4 | done | `Command` in a `Dialog` on Cmd-K over cards and commands; the ranking is the app’s: each word matches as a subsequence, any word of the query counting (`board/search.ts`). Opened, typed and picked on the mini’s screen (s10) |
| B5 | done | `Menu.popup`, the system’s menu, with Move to, Duplicate and Delete. Headless only: the Mac driver has no right click |
| B6 | done | Edit > Undo and Redo through the core’s history; the text field’s own while one has the focus. Cmd-Z and Cmd-Shift-Z on a renamed card seen on the mini’s screen |
| B7 | done | Every change is one core board operation; a renamed and moved card seen again after a relaunch on the mini |
| R1 | done | `TextView` of nsh/base, one per chapter as a row of a `List`. Seen on the Mac: s11 scrolled to the end |
| R2 | done | `TextView`'s own highlighting; mdBook's fence attributes are cut to the language. Seen on the Mac |
| R3 | done | `Plot` with `Line` and `PlotAxis` of nsh/base/plot, a pointer reads the day (`onHoverChange`). Line, axes and readout seen on the Mac |
| R4 | done | `selectable` view around the list: a selection runs across blocks and chapters, over the rows that exist (a recycled row leaves it). A drag over one paragraph seen on the Mac (s11); across chapters not tried |
| R5 | own-drawn | nsh has no system find bar: the shell's text field (native, so an input method composes; kana not tried), an own bar with count and steps, `searchMatches`. `revealRange` does not scroll a `List`, so the row is placed by `scrollToIndex` with an offset estimated from the chapter's text. A match in a code block is counted and reached but not drawn. Count, steps and the highlighted match in view seen on the Mac |
| R6 | own-drawn | Level 1 and 2 headings in a side list; `scrollToIndex`, with the same estimated offset for a later heading. A jump to a chapter seen on the Mac, to a later heading not |
| T1 | done | `setColorScheme` with light, dark and system. All three seen on the mini’s display, by click and by Cmd-Shift-L; system followed a dark desktop |
| T2 | done | On, off or the system’s answer (read by `lab-nsh`, nsh reports none) over the four sets. On and off seen on the mini’s display, Cmd-Shift-C too; the system’s Increase Contrast was not switched |
| T3 | done | The default brand and the five shipped presets through `setTheme`; the sidebar follows. Default and violet seen on the mini’s display, by click and by Cmd-Shift-A |
| T4 | done | `glassEffect` or a solid fill on nsh’s drawn sidebar and toolbar and the floating Theme controls. Both seen on the mini’s display, the switch by click and by Cmd-Shift-M |
| T5 | done | One control height from the set, `size.row-h` when regular and `size.ctl-h` when compact: buttons, fields, sidebar items, Theme rows. Both seen on the mini’s display (Cmd-Shift-D) |
| T6 | done | A swatch and name per colour role of the set on show, then the type scale. Seen on the mini’s display, light and dark |
| C1 | done | Estimate badge on the card with the title's inline editor; a column menu button (nsh's `MenuButton`, the system's menu) with "Sort by estimate" (a view sort: the core's positions stay). Badge seen on the mini’s screen (s08); the open field in the macOS host's own picture, the menu headless only |

## nsh-ios

| Item | Mark | Note |
|-|-|-|
| SH1 | done | UITabBar (`TabBar` of nsh/mobile) with the four tabs. Seen in the simulator, not on a phone |
| SH2 | own-drawn | A `NavStack` per tab on the system navigation bar with a scheme toggle; nsh has no UISearchController, so the search field in it is the app's |
| SH3 | n/a | |
| SH4 | n/a | |
| SH5 | own-drawn | nsh's drawn `Sheet` with medium and large detents (`app/components/detail-sheet.tsx`); its system sheet takes no detents |
| SH6 | done | the one spring of `app/motion.ts` (stiffness 322, damping 30.5, mass 1): screens arrive on it, card selection recolours on it, a photo’s selection ring springs in; tab selection is UITabBar’s own. Headless only, not yet seen on a device |
| SH7 | done | As on the Mac: the flying view wraps the pager, because a TSX list renders its rows a commit after the thumbnail has left. Seen in `nsh test --trace`, not yet on a device |
| SH8 | done | The system’s UITabBar and navigation bar; `glassEffect` (or solid) on the floating viewer bar, filmstrip and Theme controls. The viewer’s two not yet seen on a device |
| P1 | done | `List` with columns from the width (minimum 96 pt), recycled cells; thumbnails from the core at cell size, visible cells first. Seen on a phone: four columns, flung for several seconds |
| P2 | done | `Scroll` zoom between fit and 1:1 for pinch and double tap. Double tap seen on a phone; pinch not exercised |
| P3 | done | A horizontal `List` under the viewer that follows the current photo; a drag scrubs. Both seen on a phone |
| P4 | done | A paging `List`. A swipe to the next photo seen on a phone |
| P5 | done | A Select button, then taps mark cells. Seen on a phone |
| P6 | own-drawn | nsh’s drawn `Sheet` with author, licence and source `Link`s. Seen on a phone; no link opened |
| B1 | done | Two columns a page under a chip row, one `List` each. Seen on the iPhone, a swipe to the second page included |
| B2 | own-drawn | nsh’s drag after a long press. 20 drags between columns seen on the iPhone (s08) |
| B3 | done | The platform’s `Input` on a tap on the selected card or a double tap. On the iPhone a double tap opened it, selected, with the keyboard up. 50 typed characters and Return (s09) play in the simulator; typing not yet seen on a phone. The driver's hardware Return did not commit the field there, so the arm takes a typed newline (`text_return`, cause not proven). Kana to kanji not tried |
| B4 | own-drawn | A drawn `Sheet` with an `Input` and a ranked list. Opened from the search button and typed into on the iPhone. s10 plays in the simulator: Cmd-K with nothing focused opened the sheet and a typed newline picked the card (`text_return`; a hardware Return did not reach `onSubmit`, cause not proven). On the phone, on an earlier build, Cmd-K opened nothing; not yet seen again |
| B5 | done | `ContextMenu` with `items`, the system’s context menu. Seen opened on the iPhone after a long press |
| B6 | done | The core’s history behind the Undo and Redo buttons of the chip row; headless only |
| B7 | done | Every change is one core board operation; the dragged cards’ counts seen on the iPhone, a relaunch not tried there |
| R1 | done | `TextView` of nsh/base, one per chapter as a row of a `List`. Seen on an iPhone: s11 scrolled to the end |
| R2 | done | `TextView`'s own highlighting; mdBook's fence attributes are cut to the language. Not yet seen on a device or simulator |
| R3 | done | `Plot` with `Line` and `PlotAxis`; nsh reports no hover on a touch screen, so a held or sideways-dragged finger reads the day. Chart seen in the simulator, the touch not yet tried |
| R4 | done | `selectable` view around the list, the system's handles and menu; a selection covers the rows that exist. A selection across two paragraphs with Copy and Select All seen on an iPhone (s11) |
| R5 | own-drawn | No UIFindInteraction through nsh: the navigation bar's text field, an own bar with count and steps, `searchMatches`. The row is placed as on the Mac (`revealRange` does not scroll a `List`). A match in a code block is counted and reached but not drawn. Bar and count seen in the simulator |
| R6 | own-drawn | Level 1 and 2 headings in the shell's sheet; `scrollToIndex`, with an estimated offset for a later heading. Seen headless |
| T1 | done | `setColorScheme` with light, dark and system. Light and dark seen on the iPhone 15, system in the iPhone 17 simulator |
| T2 | done | On, off or the system’s answer (read by `lab-nsh`, nsh reports none) over the four sets. On and off seen on the iPhone 15; following the system headless only |
| T3 | done | The default brand and the five shipped presets through `setTheme`; the tab bar follows. Default and violet seen on the iPhone 15 |
| T4 | done | `glassEffect` or a solid fill on the floating Theme controls, a solid header colour when solid. The system’s UITabBar and the header button’s capsule stay glass. Both seen on the iPhone 15 |
| T5 | done | One control height from the set, `size.row-h` when regular and `size.ctl-h` when compact: buttons, fields, Theme rows. Regular seen on the iPhone 15, compact headless only |
| T6 | done | A swatch and name per colour role of the set on show, then the type scale. Seen on the iPhone 15, light and dark |
| C1 | done | Estimate badge on the card with the title's inline editor; a column menu button (nsh's `MenuButton`, the system's menu) with "Sort by estimate" (a view sort: the core's positions stay). Headless only, not yet seen on a device |

## exact-mac

| Item | Mark | Note |
|-|-|-|
| SH1 | done | The window's own sidebar (NSSplitView) from the `tablist` with `toolbarPlacement="sidebar-adaptable"`. Seen on the mini's screen |
| SH2 | done | The page’s `header` as the window toolbar, with a search field and the scheme button. Seen on the mini’s screen; the search filters Photos by title and author, and the Reader searches by its text |
| SH3 | done | The system's status item (`-exact-menu="status"`) with the counts, Open and Quit. The counts read from the app, the menu not yet opened on screen |
| SH4 | done | Menu items with key equivalents for every action of the shell; screen rows add theirs. Each shortcut answers in the hidden app, the menus not yet opened on screen |
| SH5 | n/a | |
| SH6 | done | One `-exact-spring` for 0.35 s and 0.85 (`app/motion.contract`) on selection rings, chosen segments and swatches, cards that change place in a column and a page coming back on show. The sidebar switch itself is the system’s, a page’s first visit does not fade, and a card moved to another column appears there. Of these only the viewer’s travel (SH7) was watched on a screen |
| SH7 | done | Exact’s `sharedElement` with a layout transition on the same spring: the picture grows from its cell into the viewer and back to the current photo’s cell, and an open turned around halfway follows at once. Filmed in a macOS VM; Reduce Motion not switched there |
| SH8 | done | The window’s sidebar and toolbar are the system’s glass; the Theme panel, the viewer’s two bars and the contents panel take `backgroundMaterial="glass"`, solid when glass is off. The viewer’s bars seen in a macOS VM, the contents panel not opened there |
| P1 | own-drawn | A virtualized `list` of rows of buttons, the column count from the width; thumbnails of all 10,000 from `imageio` in `lab-core`, asked in one window a range. Checked in the hidden development app |
| P2 | own-drawn | Pinch, scroll and double click up to 1:1, with the image’s frame computed by the arm. 1:1 and back checked in the hidden app; the gestures are not yet tried by hand |
| P3 | done | A strip of cells recentred on the current photo that scrubs by drag. It follows the arrow keys in the hidden app; the drag is not yet tried |
| P4 | done | Arrow keys in the grid and the viewer, and the same moves as menu items |
| P5 | own-drawn | Shift and command clicks with the arm’s own selection and ring; the menu extends it from the keyboard. The modified clicks are not yet tried by hand |
| P6 | own-drawn | A column beside the grid or the viewer with title, author, licence and source links. Seen in the hidden app |
| B1 | done | One virtualized `list` per column, 4 x 200 cards. Seen in a macOS VM |
| B2 | blocked | A release on a `link` runs no drop (expo/exact#18693); a box over each card takes it during a drag. A long drag across several columns can still stop receiving its events and drop nothing. Short drags and Opt-Cmd-arrows move and save |
| B3 | done | The title becomes a field, saved on Return or blur, Escape drops it. Kana was submitted through the debug control socket; kana to kanji conversion is not tried until ex-drive |
| B4 | done | Cmd-K opens a dialog over cards and commands, fuzzy match in `local/lab`; no platform control. Opened with a real Cmd-K in a macOS VM |
| B5 | done | The system context menu with a Move to submenu, Duplicate and Delete. Seen in a macOS VM |
| B6 | done | The core's undo and redo, Cmd-Z and Cmd-Shift-Z |
| B7 | done | Every change is a core call; the board re-reads on the core's revision |
| R1 | done | The corpus as one row per heading section in a virtualized `list`; headings, lists, tables, quotes and code are Contract elements built from blocks the core parses. Seen in the debug build |
| R2 | done | The core highlights Rust and TypeScript into coloured spans. The corpus has no TypeScript fence; a core test covers it |
| R3 | own-drawn | Contract has no chart: one SVG path with text axis labels, and a readout and rule under a dragged pointer |
| R4 | done | `user-select="text"` on the list: per Exact's docs a selection crosses paragraphs and chapters, rows off screen included. No selection was dragged or copied here |
| R5 | own-drawn | The toolbar's search field with our own count, next and previous (Cmd-G, Cmd-Shift-G); the match is highlighted and scrolled into view. IME input not tried |
| R6 | done | Level-1 and level-2 headings in a panel over the text; a row jumps with `scrollIntoView` |
| T1 | done | `setScheme` with light, dark and system, from the Theme panel and the toolbar button. Light and dark seen on screen and in a snapshot |
| T2 | done | On, off or the system’s answer (`exactViewport().prefersContrast`) picks one of the four sets through the `increased` mode of app.forma. On and off seen in a snapshot of the hidden app; the system’s Increase Contrast was not switched |
| T3 | done | The default brand and the five shipped presets through the `accent` mode of app.forma, and `accent-color` on the root; a colour role such as `AccentColor` may not vary by a mode. Default and violet seen on screen. The window’s sidebar and toolbar keep the Mac’s own system accent |
| T4 | done | Liquid Glass (`backgroundMaterial="glass"`) or a solid fill on the floating Theme panel. Both seen on screen. The window’s sidebar and toolbar are the system’s and stay glass |
| T5 | done | The panel’s rows and controls take `size.row-h` when regular and `size.ctl-h` when compact. Both seen on screen. System controls, the sidebar and the toolbar keep the system’s size: a mode changes only colours in a native app |
| T6 | done | A swatch, name and value per colour role of the set on show, then the type scale. The roles seen on screen, light and dark |
| C1 | done | Estimate badge on the card, edited in place of the card's title line; a column menu button with "Sort by estimate" (a view sort: the core's positions stay). Headless only, not yet seen on a screen |

## exact-ios

| Item | Mark | Note |
|-|-|-|
| SH1 | done | The system tab bar from the same `tablist` as the Mac's sidebar; every tab opens its page. Seen in the simulator, not on a phone |
| SH2 | done | The page’s `header` as the navigation bar with a large title, the system search field and the scheme button. Seen in the simulator; the search filters Photos by title and author, and the Reader searches by its text |
| SH3 | n/a | |
| SH4 | n/a | |
| SH5 | done | A page presented as the system sheet: opens at medium, drags to large, closes with Done. It holds the photo’s info. Seen in the simulator |
| SH6 | done | The same styles as on the Mac. The tab bar switch is the system’s and a page’s first visit does not fade. Of these only the viewer’s travel (SH7) was watched |
| SH7 | done | The same `sharedElement` move as on the Mac, from the cell into the viewer and back. Filmed in the simulator with a temporary timer opening and closing the photo, not on a phone |
| SH8 | done | The navigation bar and tab bar are the system’s glass; the Theme panel, the viewer’s two bars and the contents panel take `backgroundMaterial="glass"`, solid when glass is off. The viewer’s bars seen in the simulator, not on a phone |
| P1 | own-drawn | A virtualized `list` of rows of buttons, four to a row on the iPhone 17, thumbnails from `imageio` in `lab-core`. Seen in the simulator, not on a phone |
| P2 | own-drawn | Pinch and double tap up to 1:1, with the image’s frame computed by the arm; 1:1 of a dataset photo is below its fit on this screen. The button’s 1:1 and back seen in the simulator, the gestures not tried |
| P3 | done | A strip of cells recentred on the current photo that scrubs by drag. Follows and scrubs in the simulator |
| P4 | own-drawn | A sideways drag of more than 64 points turns the page, the arm’s own rule and not the system pager. Seen in the simulator |
| P5 | own-drawn | A Select button and a ring on each chosen photo. Seen in the simulator |
| P6 | done | The system sheet with title, author, licence and source links. Seen in the simulator |
| B1 | done | One virtualized `list` per column, two columns a page under a chip row. Seen in the simulator, not on a phone |
| B2 | done | Draggable links with a gap at the landing place. Built, not dragged: no scripted drag in the simulator, and no phone run yet |
| B3 | done | The same inline field as the Mac, on the second tap. Covered by the headless test, not typed on a phone; kana to kanji not tried |
| B4 | done | A search sheet over cards. Covered by the headless test, not opened in the simulator |
| B5 | done | The system context menu on long press, with Move to, Duplicate and Delete. Covered by the headless test, not opened in the simulator, and its long press beside a drag not tried |
| B6 | done | The core's undo and redo, as two buttons above the board |
| B7 | done | Every change is a core call, as on the Mac |
| R1 | done | The corpus as one row per heading section in a virtualized `list`; headings, lists, quotes and code are Contract elements built from blocks the core parses. Seen in the simulator, not on a phone |
| R2 | done | The core highlights Rust and TypeScript into coloured spans. The corpus has no TypeScript fence; a core test covers it |
| R3 | own-drawn | Contract has no chart: one SVG path with text axis labels. The readout under a finger was not touched in the simulator |
| R4 | done | `user-select="text"` on each section's column: per Exact's docs a selection crosses the paragraphs of one section, not two sections or chapters (iOS refuses it on a `list`). Not tried by hand |
| R5 | own-drawn | The navigation bar's search field with our own count, next and previous; the match is highlighted and scrolled into view. IME input not tried |
| R6 | done | Level-1 and level-2 headings in a panel over the text; a row jumps with `scrollIntoView`, repeated 200 ms later because the first one aims by estimated row heights and stops short |
| T1 | done | `setScheme` with light, dark and system, from the Theme panel and the navigation bar button. The system setting seen followed in the simulator, not on a phone |
| T2 | done | On, off or the system’s answer over the four sets. The system’s Increase Contrast seen followed in the simulator; on and off only in the headless tests |
| T3 | done | The same `accent` mode as on the Mac; the tab bar takes the brand colour. Seen in the simulator with the default accent; another preset only in the headless tests, not on a phone |
| T4 | done | Liquid Glass or a solid fill on the floating Theme panel. The navigation bar and tab bar are the system’s and stay glass. Glass seen in the simulator, solid only in the headless tests |
| T5 | done | The panel’s rows and controls take `size.row-h` when regular and `size.ctl-h` when compact. System bars keep the system’s size. Regular seen in the simulator, compact only in the headless tests |
| T6 | done | A swatch, name and value per colour role of the set on show, then the type scale. The roles seen in the simulator, light and dark |
| C1 | done | Estimate badge on the card, edited in place of the card's title line; a column menu button with "Sort by estimate" (a view sort: the core's positions stay). Headless only, not yet seen on a screen |

## Accessibility walk, Mac

What `labdrive a11y` still fails after one try per gap (`spec/a11y.md`; 2026-12-28, the mini's console). rune-mac passes all 12. The three Tauri gaps (A2, A3)
came from basalt-ui and are gone with 3.68.0 (issue_12433: walked on tauri-cef and tauri-wry with stubbed reader series).

| Arm | Item | What stays |
|-|-|-|
| swift-mac | A11 | The system search field's magnifier button is 15 x 9 pt; `.searchable` has no API for it (no public issue tracker) |
| swift-mac | A12 | VoiceOver meets the toolbar's scheme button before the viewer's Close; neither a placement nor moving the item to the detail column changed the order (no public issue tracker) |
| nsh-mac | A8 | nsh drops a heading's level on macOS, its Markdown headings included (longbridge/nsh#8626) |
| nsh-mac | A11 | The search field reaches macOS as its 19 pt text line, not its box |
