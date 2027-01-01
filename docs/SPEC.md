# Basalt Lab: the fixed spec

Every arm builds exactly this. Items are numbered; `spec/PARITY.md` marks each item per arm (PROTOCOL.md section 3).
Arms: `rune-mac`, `swift-mac`, `tauri-cef`, `tauri-wry`, `nsh-mac`, `exact-mac`, `rune-ios`, `swift-ios`, `expo-ios`, `nsh-ios`,
`nitro-ios` (NitroUI, iPhone only) and `exact-ios` (Expo Exact).
The look comes from the basalt tokens (DTCG export of basalt-ui) and each platform's own conventions: system materials,
semantic colours, SF typography and Symbols on Apple stacks; Liquid Glass on navigation and floating controls only, never
on content.

## Data (all from the shared Rust core)

- Photos: the 10,000 images of `dataset/manifest.json`, decoded at display size by the core, delivered as file paths of
  a content-addressed cache (Rune may also take RGBA).
- Board: 4 columns x 200 seeded cards in the core's SQLite (title, body, label, created).
- Reader: `dataset/reader/` long Markdown (about 50,000 words, chapters of The Rust Programming Language book,
  MIT/Apache-2.0) and `dataset/reader/series.csv` (365 daily points) for the chart.
- Theme: the DTCG token sets light, dark, light-contrast and dark-contrast, plus the shipped accent presets.

## Shell

- SH1 Mac: sidebar with Photos, Board, Reader, Theme. iPhone: tab bar with the same four.
- SH2 Mac: window toolbar with a search field and a scheme toggle. iPhone: navigation bar with the same.
- SH3 Mac: a menu bar extra showing the photo and card counts, with Open and Quit.
- SH4 Mac: every action has a menu item and a keyboard shortcut.
- SH5 iPhone: details open as sheets with detents.
- SH6 Springs on selection and navigation changes (response 0.35 s, damping fraction 0.85).
- SH7 Shared-element transition from a grid thumbnail into the viewer and back.
- SH8 Liquid Glass on the sidebar, toolbar, tab bar and floating controls (system material where the stack has one, else
  marked).

## Photos

- P1 Virtualized grid of all 10,000 thumbnails; the column count follows the width.
- P2 Viewer: zoom by pinch, scroll and double-click or double-tap up to 1:1 pixels.
- P3 Filmstrip under the viewer that scrubs and follows the current photo.
- P4 Arrow keys (Mac) or swipe (iPhone) step through photos.
- P5 Multi-select with shift and command (Mac) or a select mode (iPhone).
- P6 Info panel with author, licence and source link of the photo.

## Board

- B1 Four columns, 200 cards each, scrolling per column.
- B2 Drag a card within and between columns; a keyboard alternative on Mac.
- B3 Inline edit of a card title, IME input included (Japanese kana to kanji).
- B4 Mac: Cmd-K palette, fuzzy over cards and commands. iPhone: a search sheet.
- B5 Context menu (right-click, long press) with Move to, Duplicate, Delete.
- B6 Undo and redo.
- B7 Every change persists through the core.

## Reader

- R1 The long Markdown rendered with headings, lists, tables, block quotes and code blocks.
- R2 Code highlighting for Rust and TypeScript.
- R3 One line chart of `series.csv` with an axis and a hover or touch readout (the stack's idiomatic chart library;
  basalt-ui charts in the Tauri arm).
- R4 Text selection and copy across paragraphs.
- R5 Find in document, IME input included.
- R6 Table of contents that jumps to a heading.

## Theme

- T1 Scheme: light, dark, system.
- T2 Increased contrast: on, off, follow the system.
- T3 Accent: pick from the shipped accent presets; the whole app follows live.
- T4 Glass: on or solid, for navigation and controls.
- T5 Density: compact or regular.
- T6 A preview panel showing every colour role and the type scale of the current set.

## Scenarios (`spec/scenarios/sNN-*.json`)

| Id | Journey |
|-|-|
| s01 | cold launch into Photos |
| s02 | warm launch into Photos |
| s03 | idle 60 s on Photos |
| s04 | fling the grid for 20 s |
| s05 | pass over all 10,000 photos, settle 10 s |
| s06 | open a photo, zoom to 1:1, scrub the filmstrip |
| s07 | leave Photos for Board, settle 10 s |
| s08 | drag 20 cards between columns |
| s09 | type 50 characters into a card title |
| s10 | open the palette or search, type a query, pick a card |
| s11 | scroll the Reader to the end, select a paragraph |
| s12 | cycle scheme, contrast, accent and glass 10 times |

## Change C1 (the change-cost exercise)

Each arm, after its screens are done, applies the same change: cards show the `estimate` field (0 to 13) that the core
already stores (it is in the core from the start, so C1 measures only the arm), shown as a badge on the card, editable inline, and a column menu item "Sort by estimate". The change row records
files touched, lines changed and minutes to green (PROTOCOL.md section 2).
