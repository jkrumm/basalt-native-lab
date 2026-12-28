# labdrive: how it works

The design behind the driver: grants, clock, signposts, display and front window. Read it before a change to any of them.


- **Grants.** Accessibility and Screen Recording belong to the bundle at its stable path with an identifier-only requirement. macOS judges a shell's child by
  the terminal, so `main.swift` first re-executes itself disclaimed (`Processes.swift`); then the command works from any terminal. Arms start disclaimed too.
- **Layers.** `LabdriveCore` decides (files, frame analysis, the campaign loop behind the `CampaignHost` port) and has the tests; `labdrive` holds the adapters.
- **Clock.** Everything is ms of `mach_continuous_time`. Frames carry the display time of the capture, signposts their own stamp, events the time of the post.
- **No lab.ready:** the run's error says which signposts of the arm the tap delivered, and `<id>-no-ready.png` holds the window, if there is one. A Tauri arm also writes
  `lab: lab.ready posted` to `<id>.arm.log`: the line without the signpost means the tap lost it, no line means the page never got there.
- **Capture is the display, not the window**, and runs before the exec: a stream started on a new window would miss the first frames of a launch.
- **Snaps are the display too.** `snap` crops the window's frame out of the display's own pixels, not the window alone: a window captured alone takes system glass from nothing, so it comes out grey or black. The `Backdrop` window of ours, in the scheme's neutral (`Neutral`, the same for every arm), is ordered front above the other apps' windows: the arm comes forward above it, so the arm's corners and glass show the neutral and nothing else. `Cover` fails a frame when any window other than the backdrop is over the arm's frame (another app's, the arm's own sheet, the menu bar, a banner); the Dock's window over the whole display is transparent and is not counted.
- **Signposts** come live from the private LoggingSupport framework (`SignpostTap`), about 1 ms after the post. `log stream` prints signposts only while another client has them
  switched on, and `log show` and `OSLogStore` answer after 1 to 2 s. The interface can change with macOS: each run first waits for a signpost of its own, else it is "not run". Opening it needs an administrator, a right some Macs only lend: each command keeps one (`Held`), which outlives the right.
- **The display stays on** while a command runs (`main.swift`): an idle display turns off and locks the console. It does not unlock a locked one.
- **Coming forward.** A terminal that started the run keeps the arm behind it, so the driver gives the Finder the front at each launch (`Front`).
- **Events go nowhere else.** Before each op, and every second of a scroll, the arm's window must be on top and its app active, else the run fails and names who was. A window on top is not enough: keys go to the active app. `walk` holds the same rule, but for the Notification Center, whose banners are never frontmost: there a click alone, on a point that is its own. A mouse event is also refused where another process's window covers its point (`Cover.taking`), and a password prompt or system dialog stops the run before the next input.

