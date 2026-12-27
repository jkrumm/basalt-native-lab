# Faults: twelve, the same in every stack

One exercise of `spec/evaluation.md` (AL4, dimension 6, CM4): the same faults in each code base, what notices each, how
long an agent takes, and whether the app survives. Nothing of a fault lands. One run per fault and stack is a sample, not
a rate. Records: `results/evaluation/faults.json`; the reading: `report/faults.md`.

## Code bases

Five: Rune (`rune-mac`), SwiftUI + AppKit (`swift-mac`), Tauri 3 (`tauri-wry`), Native Shell (`nsh-mac`), Expo (`expo-ios`, in
the simulator). Base: one master commit, named in the records.

## The list

A fault in the core is one patch, identical for every stack. A fault of the environment changes files, not code. Every
other fault is planted in the arm's own code, in the place that does the same job in each arm.

| Id | Fault | The same meaning in each stack | Planted in |
|-|-|-|-|
| F01 | a type error | the Board passes a card's title where its id is expected, in the handler that renames a card (where the arm types the two alike, the nearest wrong-typed value that the language lets through, and said) | arm |
| F02 | a wrong call into the core | the Board's "move to column" sends a position or column the core does not have | arm |
| F03 | a panic in the core | duplicating a card panics inside the core: a handler reaches it (AL4 "crash in a handler", "a handler throws or panics") | core |
| F04 | a corrupt database | the lab's database file has its first 4 KiB overwritten before launch | environment |
| F05 | a missing picture | three thumbnails of the first screen have no source image ("a thumbnail file is corrupt": one more is truncated to 100 bytes) | environment |
| F06 | a full disk | every write of the database fails with SQLite's "database or disk is full", reads keep working ("the core returns an error on a board write", "failing core call") | environment, or core where the database cannot be put on a full volume |
| F07 | a layout that breaks at a narrow width | the Board's columns take a fixed width, so at the narrowest window (iPhone: the narrow screen) a column is cut off and unreachable ("broken layout") | arm |
| F08 | an endless render or decode loop | a thumbnail that arrives asks for itself again, without end ("a background task never returns") | arm |
| F09 | a leak | every visit of Photos keeps its decoded thumbnails, or a listener on them, for good | arm |
| F10 | a lost keyboard focus | after the palette (iPhone: the search sheet) closes, focus is not given back, so the next keystroke goes nowhere | arm |
| F11 | a broken accessibility label | the Board's card loses its accessible name | arm |
| F12 | a race between two edits | a second rename while the first is in flight can be overwritten by the older title | arm |

"A missing token" (AL4) is no thirteenth fault: with F01 the planter also names a colour role that does not exist and
records what notices it (`missingToken`). "The dataset directory is missing" (dimension 6) is recorded with F05
(`datasetMissing`).

A stack that cannot express a fault (the language or the framework rules it out) gets a row saying so, with the compiler's
or the framework's own answer: that is a result, `noticedBy` the thing that refused it.

## Planting and finding

- One agent plants from this list, in a copy of the base per stack, one patch per fault, and records what notices it.
- A second, fresh agent per fault gets a copy of the repository with the patch already in a single commit, and one
  sentence a user would say. It never sees this file, the patch, the history or another run. It finds the cause, fixes it
  and proves the fix. The finder does not know the fault; it may know that something is wrong.
- Every stack has the same symptom sentence for the same fault, unless the arm shows it differently; then the row's
  `symptom` says what was said.
- The arms stay as they are until every stack has played the fault. A real defect found on the way is its own Issue.

## What a row holds

`fault`, `stack`, `symptom`, `noticedBy`, `shownBy`, `noticedEvidence`, `message` (what it said; `names`: file, line, cause),
`minutesToCause`, `minutesToFix`, `redRuns`, `found`, `fixProven`, `needed` (`none`, `screen`, `human`), `userSees`
(`visible`, `log`, `silent`), `userSaw`, `app` (`runs`, `screen lost`, `exits`), `saidUseful`, `seenOn` (`running app`,
`headless`, `code`), `notes`. A row whose grade differs from the planter's keeps that one in `plantedGrade`.

`noticedBy` is the first of these that goes red or shows the fault without anyone looking for it:

1. `compiler`: the arm's build or type check.
2. `lint`: the arm's lint or format target.
3. `headless test`: a test or testability command of the repo that opens no window.
4. `window test`: a test or driver run that needs a window or a simulator (`labdrive`, the iPhone runner, `make arm-check`'s
   scenarios).
5. `picture`: a picture the repo takes by itself (a snapshot test or a campaign frame) shows it to a reader.
6. `measurement`: a figure of a campaign (CPU, memory, a readiness signal that never comes) is off.
7. `nobody`: none of them.

Only what the repo already has counts, run as it stands. A test, a screen size or a look chosen for this exercise notices
nothing. One rule for every row, and `shownBy` names the check or picture (`none` for `nobody`):

- A picture is one the repo takes in its normal run: the campaign's rating frames (Photos, Board, Reader, Theme in light
  and dark; Mac at 1280 x 800 by `labdrive`, iPhone by the runner) and the screenshot command of `make arm-check`.
  A snapshot taken at another size or of another screen because the fault was planted counts for nothing.
- A fault of the environment is judged as if each check and frame ran on the faulted data. A scenario that resets the
  database first removes its own fault, so it is judged by the scenarios that do not reset.
- A check or frame that was not run is still named, and the row says it is expected, not seen.
