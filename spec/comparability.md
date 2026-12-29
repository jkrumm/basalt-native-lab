# What every arm holds equal

The readings of docs/PROTOCOL.md section 3 that an arm can get wrong without any check going red. An arm row conforms to this
file; it changes in its own commit with the reason.

## Photos grid

| Figure | Mac | iPhone |
|-|-|-|
| Smallest cell, gap | 140 pt, 4 pt | 96 pt, 2 pt |
| Thumbnail asked of the core, longer edge | the cell's width times the window's scale, rounded up | the same |
| Filmstrip thumbnail | the strip cell's width times the scale, rounded up | the same |

- The scale is read from the window, never written down: the agent lane is 1x, the owner lane 2x.
- 1:1 in the viewer is one image pixel per device pixel.
- No decode and no thumbnail call on the UI thread, nor on the thread that runs the app's own code (the JavaScript thread, the
  engine thread). How many run at once is the stack's own choice, and stands in the arm's `AGENTS.md`.
- Visible cells are served before cells of the overscan.

## Signposts and controls

- `lab.ready` on Photos: the thumbnails of 20 visible cells are decoded and the frame that holds them has gone out. A failed
  decode does not count, and an arm whose database, manifest or dataset did not open posts nothing.
- A frame that has gone out is not yet on screen. An arm does not wait longer to make up for it: the Mac driver ends a
  start on the first refresh whose `photos.grid` shows the thumbnails, the same for every arm
  (`docs/labdrive-definitions.md`). A start figure without that check (the iPhone lane) is early by the display's lag.
- `lab.ready` elsewhere: the screen's data is laid out, not an empty container.
- `lab.presented`: the frame that holds the visible reaction, not the frame after a script heard of the input. Where the
  system draws a character by itself, the stamp hangs on that draw.
- The input delay holds back what is seen. A control that delays only the stamp proves nothing.
- `--lab-reset` removes everything a first launch would not have: the database, the thumbnails, and the caches of the stack
  itself (web storage and web cache, an image library's disk cache).

## Marks

`own-drawn` is for an item whose control the platform has (sidebar, toolbar, tab bar, sheet, context menu, find bar, glass) and
the arm draws itself, in a canvas, in Rust or in the DOM alike. Where the platform has no such control (the Cmd-K palette, the
filmstrip) a full build is `done`. An item that lacks part of its SPEC line is not `done`: finish it, or mark it by PROTOCOL.md
section 3 with the issue.

## s06 and s11: the same work

In s06 and s11 every Mac arm does the same work and ends the same way. Drag and wheel distances differ only because the layouts differ, and no timed figure is touched.

- **s06:** Every arm scrubs 14 photos and ends on photo 15 of 10,000. Thumbnail pitch differs, so each arm file sets its drag length from `viewer.filmstrip.end` to `viewer.filmstrip.start`: 14 pitches where the strip rounds the drag (Rune, Tauri), 14.5 where it truncates (SwiftUI, Native Shell). A changed thumbnail size or gap moves that target.
- **s11:** Every arm scrolls the whole book to its end and selects the last paragraph. Page height, and so wheel travel, differs with type and column width. SwiftUI's travel is unstable (149405 pt in one run, 356655 pt in another, both reaching the end), likely because of its lazy layout (not proven). The wheel calls the end after 3 s without change; a 1 s wait had ended SwiftUI's run mid-book.
- **Which figures:** Neither scenario times a figure (no `kpi`). Both feed the same-screen frames for the blind rating and the testability point for passing all scenarios.

| Arm | Filmstrip pitch (px) | s06 drag (px) | s11 wheel travel (pt) |
|-|-|-|-|
| rune-mac | 64 | 896 | 136876 |
| swift-mac | 68 | 986 | 149405 to 356655 |
| tauri-cef | 64 | 896 | 170027 |
| tauri-wry | 64 | 896 | 181300 |
| nsh-mac | 68 | 986 | 156855 |
