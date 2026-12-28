# Faults: the same twelve in five stacks

Of 59 planted faults, 22 are noticed by nothing the repo runs: no compiler, lint, test, campaign picture or campaign figure. A 23rd went unnoticed too: Expo already loses keyboard focus, so nothing was planted there. A race between two edits and a lost keyboard focus went unnoticed in all five stacks, a full disk in all four Mac stacks, and a narrow-width layout break and a leak in three.

A fresh agent, given only one sentence a user would say and a copy of the repo with no history, found, fixed and proved 58 of the 59. It missed the lost accessibility label in Native Shell, and also the unplanted focus defect in Expo. Median time to a proven fix was 8 to 16 minutes per stack.

One run per fault and stack gives a sample and no rate. Minutes include waiting on a machine loaded with many agents, so they do not rank the stacks. Some checks and pictures that would notice a fault are marked "expected, not run". During the fault runs the Mac screen was locked and no app window was opened, so what the user saw on Mac stacks comes from headless runs, offscreen windows or code reading. Expo ran in the iPhone simulator.

The list and the grading rule are `spec/faults.md`; every row is in `results/evaluation/faults.json`. Base: master 91b2bec.
Rune, SwiftUI, Tauri (wry) and Native Shell are the Mac arms; Expo is the iPhone arm in the simulator.

## Faults nobody noticed

| Fault | Stacks | Where, and what the user gets |
|-|-|-|
| F10 a lost keyboard focus | 5 | Rune (on screen), SwiftUI (nothing), Tauri (nothing), Native Shell (on screen), Expo† (on screen) |
| F12 a race between two edits | 5 | Rune (nothing), SwiftUI (on screen), Tauri (nothing), Native Shell (nothing), Expo (on screen) |
| F06 a full disk | 4 | Rune (log only), SwiftUI (on screen), Tauri (on screen), Native Shell (on screen) |
| F07 a layout that breaks at a narrow width | 3 | Rune (on screen), SwiftUI (on screen), Native Shell (on screen) |
| F09 a leak | 3 | Rune (nothing), Native Shell (nothing), Expo (nothing) |
| F02 a wrong call into the core | 2 | Tauri (on screen), Expo (on screen) |
| F11 a broken accessibility label | 1 | Rune (nothing) |

"Nothing" means neither the screen nor a log said anything. Tauri's and Expo's wrong call into the core says "column 200
not found" and nothing about why.

## What noticed it first

† Expo F10: nothing was planted, it is the arm's own defect; its finder had no running app (as for Expo F04 to F12).

`*` marks a check, picture or figure that would notice it and was not run for this fault. Such a cell is read from code
or from a headless equivalent.

| Fault | Rune | SwiftUI | Tauri | Native Shell | Expo |
|-|-|-|-|-|-|
| F01 a type error | compiler | compiler | compiler | compiler | compiler |
| F02 a wrong call into the core | headless test | headless test | nobody | headless test | nobody |
| F03 a panic in the core | headless test | headless test | headless test | headless test | headless test |
| F04 a corrupt database | window test * | window test * | window test * | window test * | picture |
| F05 a missing picture | picture * | picture * | picture * | picture * | picture * |
| F06 a full disk | nobody | nobody | nobody | nobody | window test |
| F07 a layout that breaks at a narrow width | nobody | nobody | lint | nobody | picture * |
| F08 an endless render or decode loop | measurement * | measurement * | measurement * | measurement * | measurement |
| F09 a leak | nobody | measurement * | measurement * | nobody | nobody |
| F10 a lost keyboard focus | nobody | nobody | nobody | nobody | nobody † |
| F11 a broken accessibility label | nobody | headless test | window test * | window test * | headless test |
| F12 a race between two edits | nobody | nobody | nobody | nobody | nobody |

- The type error is the only fault every stack's compiler refuses.
- Expo's full disk counts as noticed only because its app exits during `s08`. Where a stack keeps running, `s08` and
  `s09` check only that the screen changes, so a lost write goes by unseen. Expo is not better covered here.
- The one lint catch is Tauri's narrow layout: basalt-ui's lint refuses the fixed width the fault was planted with. A
  fixed column width without the wrapper passes lint and keeps the column reachable.
- Every picture is a campaign frame or the `arm-check` screenshot. A snapshot at another width shows the cut-off column in
  every stack, but the repo takes none.
- A missing colour role (AL4) is refused by the compiler in Rune and SwiftUI and by lint in Tauri. Nothing in Native
  Shell or Expo goes red (nsh's bundler warns with file and line); there only a Board frame shows the card without its
  background (expected, not run).
- A missing dataset directory: Expo, SwiftUI and Tauri show an empty or blank grid with no message, Rune empty screens,
  Native Shell "The lab did not open" with the path.

## The agent

Minutes to the cause / minutes to a proven fix / red runs, from the finder's own stamps. "screen" means the finder says
a screen is needed to be sure.

| Fault | Rune | SwiftUI | Tauri | Native Shell | Expo |
|-|-|-|-|-|-|
| F01 a type error | 2.7 / 10.9 / 1 | 4.5 / 10.1 / 1 | 0.2 / 1.5 / 3 | 0.2 / 17 / 2 | 0.4 / 32.8 / 2 |
| F02 a wrong call into the core | 0.2 / 13.9 / 3 | 0.2 / 5.4 / 1 | 0.5 / 1.1 / 5 | 5.2 / 16 / 1 | 0.6 / 38.2 / 2 |
| F03 a panic in the core | 0.2 / 13.7 / 2 | 0.4 / 11.9 / 1 | 0.4 / 4.1 / 1 | 0.3 / 17.5 / 2 | 0.3 / 88.9 / 3 |
| F04 a corrupt database | 0.6 / 2.4 / 0 | 0.5 / 9.1 / 2 | 0.8 / 13.5 / 1 | 0.6 / 35.3 / 0 | 0.7 / 2 / 1 |
| F05 a missing picture | 0.5 / 19.3 / 1 | 0.5 / 10.8 / 1 | 0.4 / 17.3 / 1 | 1.3 / 18 / 1 | 0.7 / 2.2 / 1 |
| F06 a full disk | ? / 11.1 / 1 | 2.2 / 2.4 / 1 | 0.6 / 11.5 / 0 | 2.5 / 2.5 / 0 | 0.8 / 4.2 / 1 |
| F07 a layout that breaks at a narrow width | 0.3 / 9.4 / 2 | 0.3 / 26.6 / 2 | 0.3 / 24.3 / 0 | ? / 14.2 / 1 | 0.4 / 5.7 / 1 |
| F08 an endless render or decode loop | 0.4 / 10.6 / 2 | 0.2 / 20.8 / 6 | 0.3 / 13.2 / 1 | 0.4 / 16.1 / 2 | 0.6 / 20.5 / 2 |
| F09 a leak | 0.2 / 6.7 / 2 | 0.7 / 4.5 / 3 | 0.2 / 6.5 / 1 | 0.2 / 22.6 / 6 | 0.3 / 7.7 / 0 |
| F10 a lost keyboard focus | 8.5 / 15 / 5 | 3.2 / 37.3 / 4 | 0.5 / 4.7 / 0 | 8.5 / 13.8 / 2 | not found |
| F11 a broken accessibility label | 0.2 / 8.9 / 2, screen | 5.2 / 5.8 / 2 | 0.2 / 9.1 / 1 | not found | 0.3 / 9.7 / 1 |
| F12 a race between two edits | ? / 7.2 / 1 | 1 / 13.2 / 1 | 0.5 / 0.8 / 1 | 10.6 / 13 / 7 | 0.1 / 17.2 / 2 |

Read with care:

- The finders ran while other finders and other work loaded the host; several minutes of most fixes are slot waits and
  builds. Expo F01 to F03 also waited for simulator builds and are not comparable with the later Expo rows, which had no
  simulator: one batch afterwards played the faulted and the fixed app.
- Expo F12: the fixed app was seen on the simulator, the faulted one was not (the simulator server died). The fault
  rests on a headless test that was red before and green after.
- Swift F10 counts as found: the fix restores focus on closing the palette but leaves the planted line.
- Native Shell F07 was fixed differently from the plant (horizontal scrolling). Native Shell F06's full disk had filler
  files whose names gave the cause away.
- Finders were told not to look outside their copy; a few saw another folder's name or file times in a listing and say
  they did not use them.

## Did the app survive and say something useful

What the user gets, whether the app runs, and "says why" where the message helps.

| Fault | Rune | SwiftUI | Tauri | Native Shell | Expo |
|-|-|-|-|-|-|
| F01 a type error | log only, runs, says why | log only, runs, says why | on screen, runs | on screen, runs, says why | on screen, runs |
| F02 a wrong call into the core | log only, runs, says why | on screen, runs | on screen, runs | on screen, runs, says why | on screen, exits, says why |
| F03 a panic in the core | on screen, exits, says why | on screen, runs | log only, runs | on screen, runs | on screen, exits, says why |
| F04 a corrupt database | log only, runs, says why | on screen, screen lost, says why | on screen, exits, says why | on screen, screen lost, says why | on screen, screen lost, says why |
| F05 a missing picture | on screen, runs, says why | nothing, runs | on screen, runs | on screen, runs | on screen, runs, says why |
| F06 a full disk | log only, runs, says why | on screen, runs, says why | on screen, runs, says why | on screen, runs, says why | on screen, exits, says why |
| F07 a layout that breaks at a narrow width | on screen, runs | on screen, runs | on screen, runs, says why | on screen, runs | on screen, runs |
| F08 an endless render or decode loop | nothing, runs | nothing, runs | nothing, runs | nothing, runs | nothing, runs |
| F09 a leak | nothing, runs | nothing, runs | nothing, runs | nothing, runs | nothing, runs |
| F10 a lost keyboard focus | on screen, runs | nothing, runs | nothing, runs | on screen, runs | on screen, runs |
| F11 a broken accessibility label | nothing, runs | nothing, runs | nothing, runs | nothing, runs | nothing, runs |
| F12 a race between two edits | nothing, runs | on screen, runs | nothing, runs | nothing, runs | on screen, runs |

Rune's panic in the core ends the app by a reading of the code ("Expected: the app quits on Duplicate (not yet seen in a
window)"): expected, not yet seen.

## Errors and stability, as the arms are today

| | Rune | SwiftUI | Tauri | Native Shell | Expo |
|-|-|-|-|-|-|
| A failed board write | stderr only; old state stays | alert | toast with the core's text | red line that stays | not caught: the Release app ends |
| Panic in the core | app expected to end | arrives as a thrown error, alert, app goes on | promise never answers, the Board stops reacting, stderr | promise rejects, red line | app ends |
| Type forces handling (ES3) | a `Result`, dropped unshown with `.ok()` | `try` forced, `try?` discards silently | `Result` in Rust; nothing in TypeScript, the error is a string | nothing in TSX, the error is a string | nothing |
| Release crash names (ES4) | panic text with file and line on stderr only; no dSYM | Swift symbolicates with the dSYM; Rust frames without lines | panic text on stderr only, no crash report for a command panic | addresses, symbols stripped | no file or line, JS or Rust (seen) |
| Containment the stack offers, unused | `recover_panics` | typed throws, `LocalizedError` | a structured error type | `ErrorBoundary` | `ErrorBoundary`, global JS handler |

ES4 is read from configuration and documentation except where "seen" is written. ES5: the leak and loop faults are
planted ones. Two real defects were found: Expo and SwiftUI lose keyboard focus after search or the palette closes, with
no fault planted (each its own Issue). Tauri's footprint grew from 71 MB to 770 MB over 30 headless visits of Photos on
the unchanged base; the window grows too (below).

## Tauri's Photos footprint in the window

The Tauri app on macOS (wry window, WKWebView) kept memory on every visit of Photos for two reasons. The fixed one: after the arrival faded in through the Web Animations API (`Element.animate`), WebKit kept the whole removed screen. Running the same spring from JavaScript, via an `onUpdate` handler on the motion element, frees it. Desktop Chrome never showed the leak: in headless Chrome, with a forced garbage collection, the page held 998 DOM nodes after each of visits 1, 5, 10 and 15.

WebKit still retains compositing layers' graphics backing stores in the WebContent process, about 370 MB after 30 visits (`footprint`: "Owned physical footprint (unmapped) (graphics)"). They survive a low-memory notification, although layer objects do not grow in number. A grid without pictures kept the same amount. Only removing the arrival animation keeps them flat: a fade alone, a slide alone, or a slide using CSS `top` still leaves them (second table).

SPEC SH6 requires the spring, so the arrival stays, and the footprint after 30 visits is not within 100 MiB of that after 5. Without a low-memory notification, the at-rest figure stays high, largely from freed memory WebKit returns only under pressure. Whether real macOS memory pressure frees the graphics stores was not tested.

Footprint in MiB at 30 s rest, visits of Photos from Board on the mini at base d7576cd, read beside a labdrive run. The first two columns are the sampler's sum of the app and its WebKit helpers, one value per run; the last is `footprint` on WebContent alone after `notifyutil -p org.WebKit.lowMemory`. No raw file is committed.

| Build | After 5 visits | After 30 visits | WebContent after the notification |
|-|-|-|-|
| As it was | 285, 290 | 865, 932 | 674 |
| Arrival off the Web Animations API (the app now) | 311, 316, 299 | 813, 846, 886 | 473 |
| The same with no arrival animation (not shipped) | 248 | 401 | 85 |

`heap` on WebContent after 30 visits counted 16,833 `div` elements and 121 `WebAnimation` objects as it was, 2,851 to 3,399 and 1 now. It counted 79 `PlatformCALayerRemote` objects after 5 visits and after 30.

"Owned physical footprint (unmapped) (graphics)" of WebContent after the notification, one run each. The variants of the arrival were built on top of the fix and not shipped; three of them ran for 15 visits, so compare them per visit.

| Build | Visits | Graphics backing stores (MB) |
|-|-|-|
| As it was | 30 | 367 |
| As it was, grid without pictures | 30 | 367 |
| Arrival off the Web Animations API (the app now) | 30 | 367 |
| No arrival animation | 30 | 21 |
| Fade only | 15 | 97 |
| Slide only | 15 | 191 |
| Fade and a slide by CSS `top` | 15 | 191 |

Without an arrival animation the sum in the first table still rises from 248 to 401 MiB. That rise is WebKit malloc, not graphics, and the notification brings WebContent down to 85 MB.

## What is not proven

- No Mac window was opened for the fault runs (the footprint runs above came later). The cells marked `*` and Rune F03 wait for a run on an unlocked console.
- One run per fault and stack: a sample, not a rate.
- The plants are not equal in every detail: each arm expresses the leak (F09) and the lost focus (F10) its own way, so a
  difference in F09 may come from the plant.
- F03 was not one identical patch everywhere. Native Shell's checks were measured with its own line, and Expo's app was
  first seen ending on an earlier variant of it; the finders all got the shared patch.
- Tauri CEF was not played.
