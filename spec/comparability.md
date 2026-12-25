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
