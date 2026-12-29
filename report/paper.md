# One app in six stacks

A lab report on Rune, SwiftUI, Tauri 3, Native Shell, Expo and NitroUI, 21 to 30 December 2026.

## Abstract

In ten days and about 580 commits we built the same app in six stacks on one shared Rust core. We measured the Mac apps and let one experienced user rate them by hand. We planted the same twelve faults in five code bases, gave coding agents the same two changes and mapped 29 features per stack.

On the Mac, no stack was unusable. Speed separated them less than system reach, interrupted motion, memory and app size. The largest measured gap, stutter in Tauri on Apple's web view, was not felt by the user. The repo's own checks missed 22 of 59 planted faults, and two kinds of fault slipped through in every stack.

There are no comparable iPhone speed figures, and the iPhone hands-on session is still open. Windows and Linux were never run.

## 1 The question

Which stack should a small team take for a native or desktop app, when coding agents do much of the work? We wanted the parts that hurt in real products: large image grids, drag and drop, inline editing, long text, menus and accessibility.

The answer holds for one kind of app and one kind of team. Section 8 says where it stops.

## 2 What was built

**The app.** Basalt Lab has four screens, fixed in [docs/SPEC.md](../docs/SPEC.md). Photos has a grid of 10,000 pictures and a viewer with zoom and filmstrip. Board has 800 cards with drag, inline edit, command palette and undo. Reader shows about 50,000 words with a chart and find. Theme switches scheme, contrast, accent, glass and density.

**The core.** Data, thumbnails, board history and test controls live in one Rust workspace ([core/](../core)). Rune, Tauri and Native Shell reach it from Rust. SwiftUI, Expo and NitroUI reach it through generated Swift or TypeScript bindings.

**The tokens.** Colours, type and spacing come from one export of the basalt-ui design tokens, translated for each stack ([tokens/](../tokens)).

**The arms.** An arm is one app on one stack and platform.

| Stack | Pinned version | Mac | iPhone | How it draws |
|-|-|-|-|-|
| Rune | revision `ff611433` | yes | yes | its own renderer, in Rust |
| SwiftUI + AppKit | Xcode 27.1 | yes | yes, SwiftUI | Apple's controls |
| Tauri 3 on wry | 3.0.0-alpha.7 | yes | late trial | React in Apple's web view (WKWebView) |
| Tauri 3 on CEF | runtime 3.0.0-alpha.8 | yes | no iOS target | the same React code in a bundled Chromium |
| Native Shell | 0.11.0 | yes | yes | TypeScript over AppKit and UIKit views, some parts drawn |
| Expo | SDK 58 | no | yes | React Native |
| NitroUI | 0.8.0 | no Mac target | yes, late | React over UIKit views, without React Native |

NitroUI got its screens after the version freeze. Its marks for springs, shared transitions, glass and the first change exercise are still open in [spec/PARITY.md](../spec/PARITY.md). The Tauri iPhone build is a trial with 500 photos and no measurements.

## 3 Method

The rules are in [docs/PROTOCOL.md](../docs/PROTOCOL.md). They were written on the first day. The limits for speed and memory followed on 26 December, after a few early test runs existed and before the run reported here.

**One set of work.** Every arm uses the same photos, core, tokens and scenarios. One driver plays the scenarios on every Mac app from outside and reads the frames on screen.

**Limits before rankings.** A figure passes or fails only when all its uncertainty lies on one side of a limit. Two stacks that both pass are not ranked. Most start and response limits come from published guidance. The memory, idle and frame-interval limits are ours.

**Checks on the instrument.** Each app can be told to stall, to hold 200 MB more memory or to delay its input. If the instrument does not see it, the figure counts as not comparable.

**The frozen version.** `campaign-1`, frozen on 29 December, holds size, code lines, change cost and testability. By decision it holds **no speed or memory figure**: no quiet machine was available for the full protocol.

**The speed run.** Our speed figures come from an earlier snapshot, `snapshot-mb7`, taken on 27 December on a MacBook with a 120 Hz screen. It has three rounds per app, where the protocol asks for five to twenty. Three warnings:

- Every run failed the rule for a quiet machine. A frozen campaign would have rejected them.
- The planted stall was not seen in Tauri CEF (0 of 37), so its stutter figure is unproven.
- The planted input delay failed its check in Native Shell (0 of 50 ms), Tauri wry and Tauri CEF (43 of 50 ms, 45 needed). Their typing figures are unproven too.

**Faults.** One agent planted twelve faults per stack. A fresh agent got one sentence a user might say and had to find, fix and prove each ([spec/faults.md](../spec/faults.md)).

**Changes.** C1 adds an editable estimate and a sort to the cards. C2 adds due dates, a fifth screen, notifications and one shared list of card actions ([spec/evaluation.md](../spec/evaluation.md)). A second agent then checked the finished C2.

**Evidence grades.** Each statement about a feature is graded *lab* (seen in the app), *tried* (seen in a small probe) or *docs* (read, not run).

## 4 Results

### 4.1 How it feels in the hand

One experienced user went through eight steps on the Mac in one sitting on 29 December 2026, without blinding. He used the frozen apps and the trial build of wry described in 4.2.

![Ratings from 1 to 5 for eight steps in the Mac apps. All ratings lie between 3 and 5; the two 3s are card editing in Rune and text selection in SwiftUI.](figures/ratings.svg)

The pattern per step says more than any average:

- **Scrolling:** Tauri wry, Tauri CEF, SwiftUI and Native Shell got a 5. Rune got a 4, because previews once failed to load.
- **Interrupted opening:** Rune and both Tauri apps got a 5. SwiftUI and Native Shell, which do not turn the motion around, got a 4.
- **Dragging a card:** no app got a 5. Tauri looked best and moved in jumps. Rune, SwiftUI and Native Shell were noted as giving no drag interaction.
- **Text selection:** SwiftUI got a 3. Its selection stops at a section border in the text library we used.
- **Narrow window:** pictures flickered in Rune and Native Shell, and the SwiftUI board did not adapt.
- **Search palette:** Tauri lost a point for its look and for showing no visible focus.

The iPhone hands-on comparison has not happened yet.

<!-- iphone-ratings -->

### 4.2 Speed and memory

![Stutter in milliseconds per second for five Mac apps, three rounds each. Tauri wry reads 48, 98 and 124 against a limit of 10. The others read 10 or less.](figures/stutter.svg)

**Tauri wry misses the stutter limit in every round, and almost all of it is single late frames.** Between 85 and 94 % of its reading comes from frames shown for 16.7 ms instead of 8.3 ms, spread over the whole scroll. Its longest gap was 33 ms. SwiftUI, Native Shell and Tauri CEF read far lower, with longest gaps of 75 to 92 ms. The user rated wry's scrolling 5 of 5.

The night before, the same MacBook showed the same picture for wry (66, 76 and 139 ms/s) and CEF (4 to 5). On a shared Mac mini with a virtual 120 Hz display, one run each gave Rune 0.8, CEF 2, Native Shell 54, wry 101 and SwiftUI 508 ms/s. We do not take the last value as a property of SwiftUI: on the MacBook it read 0.4 to 31.

**Why wry misses frames is not established.** WebKit updates a page about 60 times a second by default. We counted 60.3 in the normal build and 120.1 in a second build that turns this off through a private Apple function. That build was never measured for stutter. By hand it got a 4, because some pictures arrived later.

![Start time with and without caches, idle memory and memory after 10,000 photos for five Mac apps, three rounds each, against the limits.](figures/start-memory.svg)

- **Start with caches:** Rune (341 ms) and Native Shell (309 ms) stay under 400 ms. SwiftUI (524), wry (706) and CEF (850) miss it. The driver still ended a start up to 40 ms too early on every app but Rune.
- **First start:** only Rune came under one second, and only in two of three rounds.
- **First action after a cold start:** both Tauri apps answered in about 200 ms. Rune (554), Native Shell (867) and SwiftUI (875) missed the limit of 250 ms. We did not look for the cause.
- **Typing:** 21 to 31 ms from key to screen everywhere, against a limit of 100. That difference is too small to feel.
- **Memory:** SwiftUI needs least (76 MiB idle, 176 MiB after 10,000 photos). CEF needs most: 402 MiB idle, just over the limit in every round, and 1,012 MiB, on the limit.
- **Idle processor use:** under 0.5 % of a core in every app except CEF, which stays at about 1.8 %.

### 4.3 Motion and platform habits

We pressed Escape 150 ms after opening a photo, once per Mac app. Rune and both Tauri apps turn the picture around from where it is. SwiftUI drops it and starts again from the grid cell. Native Shell removes it at once. All springs have the same settings, so the difference is how each stack, as we used it, handles a cut transition.

The habits of the Mac apps were alike: undo, find, text selection, drag and Escape work in all, and no app restores its window after quitting ([use.md](use.md)). In the iPhone simulator they differ more. Only SwiftUI has the swipe back from the edge. SwiftUI, Expo and Native Shell followed the system text size with flaws, and Rune ignored it. Rune and Native Shell were fixed afterwards.

An automatic accessibility check with 12 items passed 12 in Rune, 10 in SwiftUI and 10 in Native Shell. Tauri first passed 9 (CEF) and 10 (wry); [PARITY.md](../spec/PARITY.md) records its remaining failures as fixed by a later library version. No person has checked VoiceOver.

NitroUI 0.8.0 offers no accessibility label, trait or test id for a view. An app that needs them has to add them in Swift.

### 4.4 What each can reach in the system

For 29 rendering and system items per stack we asked: built in, reachable through a package or own native code, or not possible? One word per answer hides a lot, so read the notes in [possible.md](possible.md) before you decide.

| Stack | Built in | Package or own code | Not possible | Not known |
|-|-|-|-|-|
| SwiftUI | 28 | 0 | 1 | 0 |
| Rune | 22 | 5 | 0 | 2 |
| Native Shell | 20 | 5 | 0 | 4 |
| Expo | 19 | 7 | 2 | 1 |
| Tauri wry | 16 | 9 | 0 | 4 |
| Tauri CEF | 12 | 10 | 2 | 5 |

Half of these answers (86 of 174) come from documentation. NitroUI was not part of this count.

**App extensions are the dividing line.** Widgets and Live Activities are built into SwiftUI and Expo. Native Shell packages and signs an extension you write in Swift. In Rune and Tauri you write, embed and sign it yourself, and CEF has no iOS at all.

**Small gaps are cheap.** In Tauri, the keychain took 14 lines of Rust and the share sheet about 60.

**Media needs a check.** The stock CEF build plays no H.264 video. Expo's image package cut wide colour down to sRGB in our probe, while React Native's own image view kept it.

**Look of the system.** SwiftUI, Expo, Native Shell and wry show Apple's glass material. CEF cannot, because its web view is opaque. Rune has it on the Mac only, and there it cannot sit over the app's own content.

### 4.5 Faults: what no check notices

![Which check first notices each of twelve faults in five stacks. A lost keyboard focus and a race between two edits are noticed by nothing in any stack.](figures/faults.svg)

Nothing in the repo noticed 22 of 59 planted faults: no compiler, lint rule, test, picture or measurement. One run per fault and stack is a sample, so read no rate into it.

- **Lost keyboard focus and a race between two edits** passed unseen in all five stacks.
- **A full disk** passed unseen in the four Mac stacks. The scenarios checked that the screen changed, never that the change was saved.
- **A narrow window** broke the board unseen in three stacks, because every test picture was taken at one width. In Tauri, a lint rule of the component library refused the fixed width.
- **A leak** passed unseen in three.
- In 9 of the 22 cases neither the screen nor a log said anything.

Four weaknesses were already in our own code. SwiftUI and Expo lost the keyboard focus after search. When a save failed, Rune wrote it only to its log and the Expo app ended. All four were fixed on 27 December.

### 4.6 How coding agents work with each stack

**Finding faults did not separate the stacks.** Fresh agents found, fixed and proved 58 of 59 planted faults, with a median of 8 to 16 minutes per stack. The missed one was a lost accessibility label in Native Shell. In Expo an agent also missed the focus fault that was there before.

**The changes give samples, no ranking.** Every number is one run on a busy machine.

| | SwiftUI | Rune | Tauri | Native Shell | Expo |
|-|-|-|-|-|-|
| C1, minutes to a green check | 7 | 11 | 22 | 38 | 48 |
| C1, lines changed | 326 | 289 | 131 | 172 | 129 |
| C2, minutes, all platforms the arm ships | 43 | 14 | 38 | 63 | 19 |
| C2, lines changed | 1,478 | 1,800 | 1,134 | 1,293 | 801 |
| C2, faults found in the four parts | 9 | 5 | 4 | 6 | 3 |

C2 covers Mac and iPhone for SwiftUI, Rune and Native Shell, only the Mac for Tauri and only the iPhone for Expo. The agents for Rune and Tauri had read SwiftUI's record, and all five had read the test plan. No change needed a person. Every "green" C2 still held faults, most of them where one action is offered in several places.

**The loop after a one-line change** ends at a built app in 1 s (Native Shell), 4 to 7 s (Tauri), 6 s (SwiftUI) and 16 s (Rune). Another single run read 16 s for SwiftUI and 4 s for Rune, so only Native Shell's lead is clear. Tauri's development server shows a change in 0.3 to 0.4 s.

**Seeing the result without a screen** differs more. Rune draws real pictures of its real views headless. SwiftUI needs its own test window, and glass and the photo grid stay blank in it. Tauri's page runs in headless Chrome, which is a different engine from Apple's web view. Native Shell gives a full element tree and no picture without a logged-in screen, hence 4 of 5 testability points; the other Mac apps have 5.

### 4.7 Code, upkeep, size, build and CI

| | Rune | SwiftUI | Tauri wry | Tauri CEF | Native Shell | Expo | NitroUI |
|-|-|-|-|-|-|-|-|
| Code lines | 4,486, both platforms | 2,809 Mac, 2,435 iPhone | 3,078 | the same code | 3,993, both platforms | 2,798 | 3,224 |
| Mac app, MiB | 47 | 31 | 17 | 347 | 32 | - | - |
| iPhone app, MiB | 42 | 22 | not measured | - | 31 | 76 | 49 |

Lines exclude tests, tokens and the core. SwiftUI's two apps share 310 of their lines, so both together are 4,934. Tauri's count leaves out the component library that supplies its board, command palette and charts. NitroUI was counted after the freeze.

**Upkeep.** One trial update per stack went green without a change to the app's source. Workarounds for something the stack could not do numbered 7 to 12 per stack, from one reading each. That spread is too small to rank.

**CI.** The median hosted run took 1.3 minutes for Tauri, 6 for Rune, 23 for Expo, 25 for SwiftUI and 36 for Native Shell, mostly with caches. Tauri's figure is low because hosted CI never builds either finished app. Tauri's web code and Native Shell's whole check run on Linux; the others need a Mac. Hosted Macs were scarce: 19 of 52 SwiftUI runs and 16 of 49 Tauri runs never got one.

**Shipping.** Signing and installing could be scripted for every stack, after one-time setup in Apple's portal. Notarizing took 20 to 65 seconds per Mac app.

## 5 Findings that surprised us

**A failed limit was not felt.** We had read 98 ms/s of stutter as wry's one real weakness. Frame by frame, it was one missed refresh at a time. Next time we would judge the longest gap and the number of long gaps.

**The faster frame rate did not feel better.** Doubling the page's update rate cost a point in the hand. That is one rating of one build, so try your own grid before you ship the switch.

**The instrument was wrong several times.** A failed typing test in CEF was our click hitting the wrong button. A document test ended SwiftUI's scroll halfway because the driver waited one second instead of three.

**A real screen finds other faults.** Rune's photo grid used about 470 % of a core when idle on a 2x MacBook, a loop between its image cache and our loader. The fix brought it close to zero. A 1x virtual display could not have shown it.

**A leak can hide from the usual browser.** Desktop Chrome stayed flat while Apple's web view kept every screen it had left.

**Green meant less than we believed.** The tests of all nine arms we repeated passed 20 times out of 20. The repo's checks still missed over a third of the planted faults.

**Fewer lines did not mean less time.** In C1, Expo changed the fewest lines and took longest; SwiftUI changed the most and was quickest. The runs were days apart on a busy machine, so take it as an anecdote.

## 6 Which stack for which app

These rules are our judgment on the results above. The iPhone rules are **provisional** until the hands-on session is done.

**SwiftUI + AppKit**
- Take it when the app lives on Apple devices and from widgets, Live Activities, App Intents, menus or the keychain, or when low memory counts.
- Do not when Windows, Linux or the web must share the interface.

**Tauri 3 on wry**
- Take it when you have a web product in React and need a desktop app with the same components, or want a small download.
- Do not when the app leans on many system features, or on motion that has to hit every refresh of a 120 Hz screen.

**Tauri 3 on CEF**
- Take it when you need Chromium's behaviour on the desktop and have measured that wry is not good enough.
- Do not when 347 MiB on disk, 400 MiB idle or H.264 video matter, or when the same shell must reach phones.

**Rune**
- Take it when the interface should look and move the same everywhere and the team writes Rust, or when agents need pictures without a screen.
- Do not when users expect system controls and iPhone glass, or when the web code must be reused.

**Native Shell**
- Take it for small tools on several systems, written in TypeScript with native controls and a short edit loop.
- Do not when interrupted motion, dragging files out or pictures from a headless machine are central.

**Expo** (iPhone, provisional)
- Take it when a React team needs an iPhone app with widgets, camera and notifications from maintained packages.
- Do not when the app must also be a Mac app, or when 76 MiB is too large.

**NitroUI** (iPhone, provisional)
- Take it when a React team wants UIKit views and is ready to write Swift for what is missing: zoom, rich text, context menus, drag and drop.
- Do not when accessibility must work without own native code.

**Tauri on the iPhone** (provisional) is worth a try when a web app with a good phone layout already exists. How it feels is not known yet.

| Kind of app | First choice | Second choice | Test first |
|-|-|-|-|
| Apple only, lives from system features | SwiftUI | Expo, iPhone only | text selection, narrow windows |
| Web product that also needs a desktop app | Tauri on wry | Tauri on CEF | your largest list, on a 120 Hz screen |
| One drawn interface on every system | Rune | Native Shell | Windows and Linux, which we did not run |
| Small tools across platforms | Native Shell | Tauri on wry | the system features you need |
| React team on the iPhone (provisional) | Expo | NitroUI, or Tauri with an existing web app | swipe back, keyboard, long lists |

## 7 Rules for building well in each stack

**In every stack**

1. After a dialog, palette or sheet closes, give the focus back, and test that the next key arrives.
2. Show a failed save, keep the old state, and test it with a read-only database.
3. Put edits to the same record in a queue. Test two quick edits with the first one still running.
4. Take test pictures at the narrowest width too.
5. Declare each action once, with its title and when it is allowed. Let menus, shortcuts and palettes read that list.
6. Load visible pictures before the ones further down, and never on the thread that draws.
7. Test idle processor use and repeated screen changes on a real 2x screen.
8. Read pending notifications back. macOS dropped some of ours when we added about a hundred at once.

**Tauri.** In Apple's web view, `Element.animate` on an arriving screen kept the whole removed screen in memory. Running the same spring from JavaScript freed it: 16,833 leftover elements became about 3,000 after 30 visits. Graphics memory still grew. After 30 visits the app held 813 to 886 MiB with an arrival animation and 401 MiB without, so leave it off on image-heavy screens. Expect 60 page updates a second. The switch to 120 is private, so do not plan on it for the App Store. An image address needs a different form on wry and CEF. CEF needs signed helper apps and three entitlements, and its first window can stay blank while it waits for the keychain.

**SwiftUI.** Plan for cancelled transitions, since a matched transition does not reverse by itself. Check that your text library selects across sections. Do not trust snapshots for glass or lazy grids.

**Rune.** Keep a copy of thumbnails outside the graphics cache. Draw glass only where nothing of your own lies behind it. Set the accessibility names of drawn controls yourself; nothing warned us when one was missing.

**Native Shell.** A wrong colour name gives only a warning, so add a test. Its tool packages Mac apps unsigned or ad hoc; signing is your own step. An unfinished transition needs your own handling.

**Expo.** Catch every call into native code; an uncaught one ended the app. If a list recycles its rows, check native context menus inside it early.

**NitroUI.** Start with the list of native views you will need. Ours came to about 1,250 lines of Swift.

## 8 Limits and threats to validity

- **One app and one builder.** The app favours images, lists and text. The design system came from the same builder and was made for the web.
- **Unequal effort.** Arms started on different days and got different polish. NitroUI and the Tauri iPhone build came last.
- **A loaded machine.** Builds, faults and changes ran on a shared Mac mini with other work. Minutes include queues.
- **Single runs.** Faults, changes, rebuild times and the motion test ran once per stack.
- **Three rounds on one laptop.** The speed figures failed the quiet-machine rule and predate the frozen version. Their raw files are not in the repo.
- **One rater, not blind.** The form hid the lab's figures until a step was rated, but he could know them from earlier reports. The planned blind rating did not take place.
- **The iPhone is unmeasured.** What we say about it comes from the simulator, a few looks at a phone, code and documentation.
- **Windows and Linux were not run** in any stack.
- **Shared knowledge.** The agents had read the C2 test plan, and some an earlier record.

## 9 Open questions

1. How do the six iPhone apps feel, side by side in the hand?
2. What makes wry miss refreshes: the 60 Hz update, our list code or the image requests? Does the switch help when it is measured?
3. Why do SwiftUI, Rune and Native Shell answer the first action after a cold start so late?
4. Does macOS free the web view's leftover graphics memory under real memory pressure?
5. Do the results hold on Windows and Linux?
6. How do the apps work for someone who relies on VoiceOver?

## 10 How to repeat it

You need a Mac with Xcode 27.1 and about 3 GB for the photos.

| Step | Command |
|-|-|
| Check the machine | `make doctor` |
| Fetch and verify the photos | `make dataset-fetch dataset-verify` |
| Test the core | `make core-test` |
| Build an arm | `make swift-build-mac`, `make rune-build`, `make tauri-build ARM=wry`, `make nsh-package`, `make expo-build`, `make nitro-build` |
| Build the driver | `make labdrive` |
| Measure | `make measure LANE=owner ARMS=all CAMPAIGN=<tag>` |
| Summarize | `make report-data CAMPAIGN=<tag>` |
| Redraw the charts | `python3 report/figures/make.py` |

Read [spec/comparability.md](../spec/comparability.md) first. The feature probes are in [probes/](../probes/README.md). Signing needs your own Apple account.

## Appendix: full figures

**A. Speed and memory.** Run `snapshot-mb7`, 27 December 2026, MacBook with a 120 Hz screen, 10,000 photos. Middle of three rounds, then all rounds in order. **Bold**: all rounds miss the limit. The raw files are not in the repo.

| Measure | Limit | SwiftUI | Rune | Native Shell | Tauri wry | Tauri CEF |
|-|-|-|-|-|-|-|
| Stutter, ms/s | 10 | 0.4 (0.4, 4.6, 0.4) | 10 (1.3, 10, 10) | 2.1 (2.1, 0.4, 3.8) | **98 (48, 98, 124)** | 6.7 (3.3, 7.9, 6.7), unproven |
| Longest gap, ms | - | 17, 92, 17 | 17, 42, 25 | 33, 17, 75 | 33, 33, 33 | 25, 75, 83 |
| Start with caches, ms | 400 | **524 (524, 474, 632)** | 341 (301, 341, 367) | 309 (276, 350, 309) | **706 (656, 706, 735)** | **850 (820, 850, 880)** |
| First start, ms | 1,000 | **1,833 (1,669, 1,837, 1,833)** | 677 (1,587, 677, 667) | **1,598 (1,251, 1,598, 3,566)** | **2,223 (2,084, 2,223, 2,264)** | **2,523 (4,719, 2,518, 2,523)** |
| First action, ms | 250 | **875 (875, 883, 825)** | **554 (433, 554, 571)** | **867 (746, 875, 867)** | 200 (192, 200, 233) | 192 (192, 192, 175) |
| Key to screen, ms | 100 | 27 (28, 24, 27) | 21 (20, 21, 22) | 21 (21, 20, 21), unproven | 28 (28, 27, 29), unproven | 31 (33, 29, 31), unproven |
| Idle memory, MiB | 400 | 76 (76, 74, 77) | 113 (113, 115, 113) | 87 (92, 87, 86) | 161 (160, 161, 161) | **402 (406, 401, 402)** |
| Memory after 10,000 photos, MiB | 1,024 | 176 (179, 156, 176) | 349 (346, 349, 355) | 418 (418, 428, 417) | 400 (400, 542, 397) | 1,012 (1,012, 1,074, 1,010) |
| Kept after leaving Photos, MiB | 100 | 3 (2, 6, 3) | 4 (4, 4, 4) | 22 (16, 22, 22) | 57 (57, 57, 58) | 101 (54, 104, 101) |
| Idle processor, % of a core | 1 | 0.05 (0.05, 0.05, 0.07) | 0.08 (0.08, 0.08, 0.07) | 0.01 (0.40, 0.01, 0.01) | 0.02 (0.02, 0.02, 0.03) | **1.8 (1.8, 1.7, 2.1)** |

**B. Where the other figures come from**

| Figures | Source |
|-|-|
| Size, code lines, C1, testability | [results/campaign-1/summary.json](../results/campaign-1/summary.json), [results/change](../results/change) |
| NitroUI code lines | `scripts/kpi-loc.sh nitro-ios` on this version |
| NitroUI app size | one build at commit `063b6ac0`, record not in the repo |
| C2 | [results/change-c2](../results/change-c2) |
| Faults, web view memory | [results/evaluation/faults.json](../results/evaluation/faults.json), [faults.md](faults.md) |
| System reach | [results/evaluation/possible.json](../results/evaluation/possible.json), [possible.md](possible.md) |
| Motion, habits, rebuild, tests | [results/evaluation/use.json](../results/evaluation/use.json), [use.md](use.md) |
| CI, trial updates | [results/evaluation/upkeep.json](../results/evaluation/upkeep.json) |
| 60 and 120 updates a second | commit `1ac7c82f`, one count each |
| Rune's idle loop | commit `f3ea72d0` |
| Ratings, other stutter runs, second rebuild run | lab notes and raw files outside the repo |
