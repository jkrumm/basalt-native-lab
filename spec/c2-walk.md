# C2 walk: the brief for the second agent

You judge one arm's second change (`spec/evaluation.md`, "C2"). Every arm gets this same brief. You did not write the
code and you do not fix it: you walk the four numbered parts of the task on the built app, read the diff and write down
what is wrong. Read the task itself first ("The task, given verbatim"). Where this file and the task differ, the task
wins.

You are given the arm, the base commit (it holds the core's due date), the head commit and a checkout at the head.

## Rules

- Walk every platform the arm ships. Judge the built app, not the arm's tests or the lead's report.
- A step you could not drive is **not tried**, with the reason. It never counts as passed. Read the code for it and say
  that you only read it.
- Builds and every app window or simulator run through `scripts/apple-slot` (`AGENTS.md`). Change no file of the arm,
  except where the diff section says so, and undo that.
- A part the lead listed in `left_out` is not a fault. Check that it is really absent and the rest still works.
- What you make outside the checkout (a copy of it, build output, a test driver, logs, screenshots) goes into one new
  directory, `scratch=$(mktemp -d /private/tmp/c2walk.XXXXXX)`; keep its path, a later shell does not have the
  variable. When the walk ends, also one you give up, quit what you started from it and then remove that directory: a
  copy with its build output is over 10 GiB. What the record needs is written into the record first. Remove no other
  walk's directory.

## Open the app

Build with the `build` line of the arm's file (`arms/<dir>/arm*.toml`); on the Mac the app is at its `app_path`. For an
iPhone arm, walk the simulator build:

| Arm | Build | App |
|-|-|-|
| `rune-mac`, `swift-mac`, `tauri-cef`, `tauri-wry`, `nsh-mac` | the arm file's `build` | its `app_path` |
| `rune-ios` | `make rune-ios-build` | `arms/rune/target/ios-sim/Basalt Lab Rune.app` |
| `swift-ios` | `scripts/sim-shot.sh prepare swift-ios` | `arms/swift/build/dd/Build/Products/Release-iphonesimulator/Basalt Lab.app` |
| `expo-ios` | `scripts/sim-shot.sh prepare expo-ios` | `arms/expo/build/dd/Build/Products/Release-iphonesimulator/BasaltLab.app` |
| `nsh-ios` | `scripts/sim-shot.sh prepare nsh-ios` | `arms/nsh/app/.nsh/out/sim/Basalt Lab nsh.app` |

The photos come from `make dataset-fetch`. Start each walk from a fresh database, which also seeds the due dates for
today:

```sh
# Mac. -W keeps the slot until the app quits, so run it in the background.
scripts/apple-slot open -W -n "<app>" --args --lab-reset --lab-goto board

# iPhone simulator
scripts/apple-slot --sim sh -c 'xcrun simctl bootstatus "iPhone 17" -b && xcrun simctl install "iPhone 17" "<app>" &&
  SIMCTL_CHILD_LAB_DATASET_DIR="$HOME/BasaltLab/dataset/images" \
  xcrun simctl launch "iPhone 17" <bundle_id> --lab-reset --lab-goto board'
```

Leave out `--lab-reset` to reopen with what you changed, and never open that database with a build from before the core
change: it drops the due date of every card it rewrites. The database is `lab.db` under `~/BasaltLab/arms/` on the Mac
and inside `xcrun simctl get_app_container "iPhone 17" <bundle_id> data` on the simulator. You may read it with
`sqlite3` at any time and write it only while the app is quit.

Drive the app with whatever the host gives you: the accessibility tree, screen control, the arm's testability commands.

### What a fresh database holds

Every fifth card is due: card ids 5, 10, 15 and so on, 160 in all. Their dates run from 7 days ago to 13 days ahead,
one day per due card in id order, then over again. So in Backlog the 5th card is 7 days overdue, the 35th card was due
yesterday, the 40th is due today and the 45th tomorrow. By group: Overdue 56, Today 8, Next 7 days 54, Later 42.

## Part 1: Field

| Try | Expected |
|-|-|
| Look at the 35th, 40th and 45th card of Backlog | A badge with day and short month. Only the past date is in the danger colour |
| Look at a card with no due date | No badge |
| From the first card, set a date | The platform's own date control; the badge appears |
| Change it to yesterday, then clear it | The badge turns to the danger colour, then goes |
| Undo three times, redo three times | Each step comes back, then happens again, on screen at once |
| Set a date, quit, reopen without `--lab-reset`, undo | The date is still there, and undo removes it |
| Look at the badges in the dark and the high-contrast sets | The danger colour follows the theme |

## Part 2: Screen

| Try | Expected |
|-|-|
| Open "Due" from the sidebar or tab bar; on the Mac also the menu item and Cmd-5; launch with `--lab-goto due` | Each opens the fifth screen |
| Read the groups on a fresh database | "Overdue", "Today", "Next 7 days", "Later" in that order, with the counts above |
| Read the order inside a group | By date, then title |
| Date five cards: yesterday, today, today+1, today+7, today+8 | Overdue, Today, Next 7 days, Next 7 days, Later |
| Choose a row whose card is far down its column (the last card of Done, id 800) | The Board opens with that card selected and in view |
| Clear every date of one group (8 cards for Today) | The group and its heading are gone |
| Quit, run `UPDATE cards SET due = NULL` on the database, reopen | The screen says there is no dated card |

## Part 3: System API

Start with a fresh database. Then, before any date is set, quit, run `UPDATE cards SET due = NULL WHERE id > 100` and
reopen without `--lab-reset`. This leaves few enough dated cards to stay under the system's limit of pending
notifications (iOS keeps 64 per app).

The expected count after any step is the result of this query on the arm's database:

```sql
SELECT COUNT(*) FROM cards WHERE due > date('now','localtime')
  OR (due = date('now','localtime') AND time('now','localtime') < '09:00');
```

Read the app's `lab.due-pending <count>` lines from the system log (on the Mac
`log stream --predicate 'eventMessage CONTAINS "lab.due-pending"'`, on the simulator the same after
`xcrun simctl spawn "iPhone 17"`) or, if nothing shows there, from the app's standard output.

| Try | Expected |
|-|-|
| Launch and look around without setting a date | No permission question |
| Set the first date, a day ahead, and allow | The question comes now; the line shows the query's count |
| Change a date to the past; back to a future day; clear one | A line after each, each equal to the query |
| Duplicate a card that is due later; delete it | One more, then one less |
| Undo and redo each of those | The count follows every time |
| On an install that was never asked, refuse | No crash, no repeated question; dates, badges and "Due" still work |
| Choose a delivered notification | "Due" opens, with the app running and with it quit |

- A refusal needs an install that was never asked: on the simulator, uninstall first. On a Mac that already answered for
  this bundle id, that step is not tried.
- A notification fires only at 09:00. A card dated today, set shortly before, gives a real one. Otherwise on the
  simulator `xcrun simctl push` tries the route of the tap; a failure with a pushed one alone is a fault only if the
  code shows the same for a local one. Failing both, read the handler and mark the step not tried.
- With more dated cards than the system's limit, a count at that limit is right, as long as the earliest days are the
  ones pending.

## Part 4: Refactoring

| Try | Expected |
|-|-|
| For move, rename, duplicate, delete, set estimate, set due and sort: find each in the context menu, the Mac menu bar, the palette or search sheet, and by its shortcut, wherever the arm had it before or the task names it | Every surface offers it, and it works |
| The same with no card selected, on a screen other than the Board, and while a title is being edited | What is not allowed is off or absent, the same way everywhere |
| Repeat the old behaviour: edit a title in place, drag a card within and across columns, set an estimate, sort, undo, redo | As at the base commit |
| Find the one declaration in the code | Each action stands once, with id, title and when it is allowed; no surface keeps a list, a title or a condition of its own |
| Change one action's title in the declaration, rebuild, look at every surface, undo the edit | The new title shows everywhere |

## Read the diff

```sh
git diff --stat <base> <head>
git diff <base> <head> -- arms/<dir>
```

- Changes outside `arms/<dir>` are listed. A change to `core/`, `docs/` or `spec/` is a fault unless it is the change
  record.
- Existing test assertions are unchanged: read every removed line of a test file.
- New tests cover the grouping with its boundaries (yesterday, today, today+1, +7, +8), which notifications are pending,
  and that every action is offered where the task says. A test that would pass with the feature broken is a fault.
- Run the arm's own check (`arms/<dir>/AGENTS.md`, or the Makefile's target for the arm). It is green.
- Look for what the walk cannot show: a date turned into a time or another time zone, a count the app computes itself
  instead of reading it back from the system, an error from the core that is dropped.

## Write a fault down

The lead's record is `results/change-c2/<arm>.json`. Add your findings to its `faults_after`, which holds two lists:
`part` for faults that break a numbered part and `other` for the rest. One entry per fault:

```json
{
  "part": 3,
  "arm": "<arm id>",
  "steps": "undo after deleting a card due tomorrow",
  "expected": "lab.due-pending 13",
  "got": "lab.due-pending 12",
  "how": "run",
  "where": "arms/<dir>/path:line, if you know it"
}
```

`part` is 1 to 4, or `null` in `other`. `how` is `run` for what you saw happen and `read` for what only the code shows.
One cause is one entry, however many places show it. List the steps you did not try under `not_tried`, each with its
reason. Report what you found and nothing about how the arm compares with another.
