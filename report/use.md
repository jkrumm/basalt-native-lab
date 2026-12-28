# Using and checking the arms

All nine arms of Basalt Lab were used as a person would use them, and the stacks differ most in platform habits and in how an interrupted motion behaves, much less in whether their tests repeat. Closing a photo on the Mac while it is still opening turns the motion around in Rune and Tauri (CEF and wry), while SwiftUI drops the open image and animates from the cell again and Native Shell just removes the viewer; on iPhone the test driver cannot send that second input, so it needs a finger.

No arm brings back its window or screen after quitting, and of the iPhone arms only SwiftUI has the edge swipe back and only Rune ignores the system's larger text size. Every arm's own test suite passed 20 times of 20, although the machine was busy and the method asks for an idle one. A rebuild after a one-line edit took from about 1 second (Native Shell) to 16 seconds (Rune Mac) on a warm tree. Each of those figures is one run on a loaded host (load 7 to 14), and a cold build was not measured.

Each arm was walked once on 2026-12-28, the Mac apps on the lab's Mac mini and the iPhone apps in the simulator, so nothing here was tried on a real phone, trackpad or with VoiceOver. Every answer and its evidence is in `results/evaluation/use.json`.

The Mac walk used the builds of SwiftUI `aad5318`, Rune `66ac383`, Native Shell `d7576cd` and Tauri `deb0b4f`; the iPhone builds are from `abe4e2c`. The keyboard card move in SwiftUI and Tauri wry was re-tested on `8dc72c0` and `3a6f50a`. The accessibility counts come from later Mac builds, with the accessibility fixes merged that morning.

## Motion, loop and tests

| Arm | Reverses mid-flight (RD4) | Warm rebuild, one loaded run (AL1) | Testability (TV1) | Faults no test reaches (TV4) | Failed runs of 20 (TV5) | Automatic a11y items passed (TV3) |
|-|-|-|-|-|-|-|
| SwiftUI Mac | no, jumps | 6.2 s | 5 of 5 | 0 of 4 | 0 | 10 of 12 |
| Rune Mac | yes | 16.1 s | 5 of 5 | 2 of 13 | 0 | 12 of 12 |
| Tauri CEF | yes | 6.6 s | 5 of 5 | 5 of 26 | 0 | 9 of 12 |
| Tauri wry | yes | 4.3 s | 5 of 5 | 5 of 26 | 0 | 10 of 12 |
| Native Shell Mac | no, vanishes | 1.2 s | 4 of 5 | 4 of 9 | 0 | 10 of 12 |
| SwiftUI iPhone | ? | 6.1 s | 4 of 5 | 0 of 4 | 0 | not run |
| Rune iPhone | ? | 9.7 s | 4 of 5 | 2 of 13 | 0 | not run |
| Expo iPhone | ? | 7.6 s | 4 of 5 | 5 of 13 | 0 | not run |
| Native Shell iPhone | ? | 0.9 s | 4 of 5 | 4 of 9 | 0 | not run |

## Platform habits (UX4)

| Arm | Undo | Find | Text selection | Drag | Sheets | Back | Window restore | Dynamic Type | Reduce Motion (source) |
|-|-|-|-|-|-|-|-|-|-|
| SwiftUI Mac | yes | yes | yes | yes | n/a | Escape | no | no | no |
| Rune Mac | yes | yes | yes | yes | n/a | Escape | no | no | yes |
| Tauri CEF | yes | yes | yes | yes | n/a | Escape | no | no | yes |
| Tauri wry | yes | yes | yes | yes | n/a | Escape | no | no | yes |
| Native Shell Mac | yes | yes | yes | yes | n/a | Escape | no | no | partly |
| SwiftUI iPhone | yes | yes | yes | ? | yes | yes | no | partly | no |
| Rune iPhone | yes | yes | yes | yes | yes | no | no | no | yes |
| Expo iPhone | yes | yes | yes | yes | yes | no | no | partly | ? |
| Native Shell iPhone | yes | yes | yes | ? | yes | no | no | partly | partly |

Dynamic Type on the Mac means a text zoom in the app: none has one. "Back" on the Mac is Escape out of the viewer. The iPhone window restore column is whether a relaunch returns to the last screen.

## Faults seen on the way

- Tauri CEF: the walk first saw scenario s09 stop at the second typed character. The cause was our click target, not the stack: the double click hit the card's Estimate button, so no title field opened. With the target moved, all 12 scenarios pass.
- Rune iPhone: text did not follow the system's text size in the walked build. It does since, up to the `accessibility-large` size; the summary and the table above keep what the walk saw.
- Native Shell iPhone: at a large text size, labels on the Board and Theme screens are cut off and overlap.

## For the owner session

Each item needs a hand or an eye; none of them blocks the rest.

- iPhone, on the device: close a photo while it is still opening, in all four apps (RD4).
- iPhone, on the device: drag a card in the SwiftUI and Native Shell apps; pinch a photo in all four.
- iPhone, on the device: shake to undo in the SwiftUI and Expo apps.
- Mac: pinch and two-finger pan in the viewer; Shift-click and Command-click in the grid.
- Mac: press Cmd-Option-Right on a selected card in the SwiftUI and Tauri wry apps. The menu item moves it; the driver's synthetic chord did not, and why is not shown.
- Mac and iPhone: switch Reduce Motion on and open a photo in every app.
- The paired phone: the scenario and accessibility lanes of the four iPhone arms (TV3).
