# Swift arm: agent notes

Read before you edit anything under `arms/swift/`. Moved from the root AGENTS.md unchanged.

## Layout and rules

`arms/swift/` is one XcodeGen project (`project.yml`, the generated project is untracked): `LabMac`, `LabPhone` (`LabPhone/Theme/` copies the Mac settings and roles; `LabPhone/Board/` copies the Mac board model and fuzzy match, two columns to a page), their hello twins (the same sources with `HELLO`), `LabMacTests` and `LabPhoneTests`. `Packages/LabKit` holds what both
platforms share (port, signposts, paths, the runner) over the core's `LabCore` package and a link to the generated tokens;
never run an in-place rewrite over that link. Mac screens are `LabMac/<Screen>/`, iPhone screens `LabPhone/<Screen>/`, so
two screen rows never write one file; `LabMac/App/` is the shell and `Actions.swift` the one action table (SH4). `LabMac/Motion/` and its copy `LabPhone/Motion/` hold the one selection spring, `Motion.selection` (SH6), which every view takes. Call
`model.react` for the reaction to an input, so the input-delay control and `lab.presented` cover it. A photo step in the viewer
stamps once the new image is set instead (`photoShown`; the iPhone takes the step through `model.step`). Photos on both
platforms signals its own `lab.ready`, once the first 20 thumbnails show (all of them when fewer); the other screens signal on appear. `arm.toml` is
swift-mac's plus a `[swift-ios]` table; `arm-ios.toml` is what delivery reads. Files adapted from OpenBoard say so
(`NOTICE`). Targets: `make swift-build-mac swift-test swift-lint` and `APP_SNAPSHOT=<dir> make swift-snap` (Debug only,
with `APP_STRESS=<rounds>`; it fails while any LabMac runs, or on a `TEST RUN failed` or `not done` line from the app; under a locked console SwiftUI opens no window, so a test run
opens its own (`Testing/TestTools.swift`); a snapshot does not draw Liquid Glass, so the sidebar is blank in it: `labdrive` sees it). The Photos
grid and the Reader (`LabMac/Reader/`, Textual) are also blank in a snapshot below their toolbar. Its `ScrollViewReader` sees the contents list too,
so a section's scroll id is a string, and a far jump repeats until the section stands still (a lazy row has no height yet). A
`structuredTextStyle` on a `StructuredText` overrides every single style set outside it (`LabPhone/Reader/` sets none). The
iPhone's Reader is a `List`: in a `LazyVStack` there, far jumps left the screen blank. Find (R5) cuts the matched section
into rows around the block that holds the match (`ReaderFind.mark`, `ReaderRows`) and scrolls with the match's fraction of that
block as the anchor: `Text.Layout` tells no one where a run of attributed text sits.

A card's due date (C2): the card actions are declared once in `LabKit/CardAction.swift`, which the context menu, the Mac
menu bar, the palette, the search sheet and the shortcuts read; `LabKit/Due*.swift` holds the grouping, the reminders
(`DueScheduler` over a `ReminderCenter`, so tests never touch the system's) and the shared date sheet; the "Due" screens are
`LabMac/Due/` and `LabPhone/Due/`. `LabScreen.allCases` stays the four screens of the fixed spec; `sidebar` adds Due.

`testability/` holds arm-check's commands (spec/arm-toml.md): a test bundle of its own per platform that reads and drives
the Board in the app's process through the accessibility API (`headless.sh`; `make swift-testability`, CI runs it). The
iPhone's screenshot is `scripts/sim-shot.sh`.

On the iPhone, `make swift-build-phone swift-test-phone swift-snap-phone` run on the pinned simulator (PNGs in
`/tmp/swift-phone-shots`, never a measured number; the simulator and bundle id are shared by every worktree, so install your own
build inside the same Apple slot hold as anything that launches it; `swift-snap-phone` fails on a `TEST RUN failed` line from the app); `LabPhone/App/DetailSheet.swift` is how a screen opens a detail (SH5).
The iPhone arms share the photos in the App Group `group.com.jkrumm.basaltlab` (`LabKit.datasetURL()`, its
`Library/dataset`, filled by `make dataset-phone`); the port there also writes its footprint every second and at each `lab.ready` to `Documents/lab-footprint.jsonl`, the source of the phone's memory cells.

