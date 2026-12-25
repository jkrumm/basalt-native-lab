# sampler: agent notes

The external sampler and the results pipeline (plan row `nl-harness-sampler`). Definitions are `docs/PROTOCOL.md`'s (sections 2, 3, 7); this crate only counts. Its own Cargo workspace (`Cargo.lock` here), macOS only. Check: `make harness-check` (part of `make check-fast` when the branch touches it; fmt, clippy with warnings as errors, nextest). Run cargo under `factory slot run`.

## Commands

| Command | Does | Exit |
|-|-|-|
| `watch --pid P --family single\|cef\|wry --interval-ms 200 --seconds N --out f.jsonl [--baseline b.json]` | one line per tick: `t_ms` (mach_continuous_time), `footprint_mib`, `cpu_s`, `procs` | 2 when the pid does not exist |
| `baseline --out b.json` | the WebKit helpers that exist now; run before launching a wry arm. `watch --family wry` refuses to run without it | |
| `gates [--session] [--load-secs 10] [--exclude-pid P] [--env f.json]` | AC power, Low Power Mode off, no thermal warning, no other process at 5 % of a core, kernel_task and the baseline names together under 150 % of a core; `--session` adds `make session-check`; `--env` writes `gate_baseline_cpu` and `gate_baseline_n` of the check's sample into that env file | 3, naming the gate: `power`, `low-power-mode`, `thermal`, `load`, `baseline`, `session` |
| `env --out results/C/env/ID.json [--core-sha S] [--set key=value]` | the env fields of PROTOCOL.md section 3; the file stem is the id a record names | |
| `record --campaign C --lane L --arm A --kpi K --unit U --samples '[..]' --env ID` | appends one run to `results/C/L/A/K.jsonl`, with the env file's gate baseline fields; `--gate-failed why` marks a kept run of a snapshot | 2 on a bad id, a missing env, `--gate-failed` on a `campaign-<n>` tag |
| `control --campaign C --lane L --arm A --kind stall\|ballast\|input-delay --env ID ...` | judges a positive control, appends it to `controls.jsonl`, prints the verdict | 0 either way: the verdict is data |
| `pack --campaign C` | gzips the `.jsonl` and env files in place; readers take plain, gzip or both | |
| `report-data --campaign C [--results results]` | writes `results/C/summary.json` | 1 when env files differ in `core_sha`, `dataset_hash` or `rune_rev`, a run names a missing env, there are no arm files, or the ratings are of another set than their key |

`make report-data CAMPAIGN=C` runs the last one (a campaign absent from `results/` is looked up in `tests/fixtures/`). Make reports any failed recipe as its own error 2: read the sampler's exit code with `cargo run -- report-data` when it matters.

labdrive passes `--session` for agent-lane scroll and key-to-screen runs only. Build, size, LOC and testability never need it. A run that fails a gate is retried once, then recorded with `--rejected --reason`; a cell that cannot run is recorded with `--status "not run" --reason ...` (`blocked`, `not comparable` and `pending` the same way). A tag that is not `campaign-<n>` is a snapshot: the Mac driver keeps such a run with `--gate-failed`, and the summary says `snapshot: true` and counts them per cell (`gate_failed`).

## Definitions this crate fixed (the protocol leaves them open)

- **Quantiles:** linear interpolation between order statistics (R type 7). Bootstrap: percentile interval of the median, 10,000 resamples of the runs, seed `BOOTSTRAP_SEED`, so a summary is byte-for-byte reproducible.
- **Gap:** |a - b| / max(|a|, |b|) of the medians, in percent. "No call" when the intervals overlap (touching counts) or the gap is under 10 %. Which way is better is per KPI (`kpi.rs`): higher for testability, voiceover, blind-rating; lower otherwise. A comparison pairs arms of one platform (`ios` in the arm id, else Mac) in one lane, both cells `ok`; `basis` is `guard` for a runtime KPI in the agent lane (PROTOCOL.md section 1), which the Report does not rank.
- **Run value** (`record` without `--value`): the median of the run's samples; scroll-p95 takes the p95 of its frame intervals. The first 2 cold and warm launches are recorded with `--warmup` and skipped by the statistics.
- **Cell status:** an explicit mark wins (blocked, not comparable, not run, pending); else "not comparable" when the control that guards the KPI failed for that arm and lane (ballast: idle-mem, mem-10k, mem-retained; stall: scroll-p95, hitch-ratio; input-delay: key-to-screen), "pending" when that control was never recorded or the runs are fewer than the protocol's repeats (18 for cold, warm and tti, 10 for scroll, hitch and key-to-screen, 5 for idle and memory, else 1), else "ok". The latest verdict of a control wins.
- **Load gate:** per process, not summed: any process other than the sampler, its ancestors and the `top` it runs at 5 % of one core or more over the window fails and is named. A process that started and ended inside the window is not seen.
- **Gate baseline:** kernel_task and the processes listed in `$XDG_CONFIG_HOME/basalt-native-lab/gate-baseline` (default `~/.config/basalt-native-lab/gate-baseline`) are out of the 5 % rule. The file has one entry per line, `#` comments and blank lines ignored; it lives outside git because the entries are host details. A line without a space or `/` is a top command name. A line with either matches a process whose full command line (`ps -o command=`, read once per gate, only for processes at 5 % or more) contains it, so one service of a shared runtime can be listed without hiding the others; such a process under 5 % is neither in the sum nor the count. Their summed CPU over the same window must stay under 150 % of one core, else the `baseline` gate fails and names the sum. top cuts a name to 16 characters, so a longer name entry matches its cut form. No file means only kernel_task. A campaign's env file and run lines carry the sum and the count of the run's gate, never the names. The phone lane has one env file for all runs, so there the run lines are the per-run record. Factory leads and test slots are never baselined: the quiet window is still required.
- **MacBook baseline (not written):** its always-on processes go in its own gate-baseline file, by command name, read with `top -l 2 -o cpu` while the MacBook is idle. Write it only after the factory agent there says the MacBook is free (`agent-note`). Until then its `gates` fail on those processes, and that is recorded, not patched.
- **CPU of a family:** summed over every process the family has had; an exited process keeps its last reading, so `cpu_s` never falls. Idle CPU is `(cpu_s end - cpu_s start) / seconds`.
- **Core sha:** the last commit that touched `core/`, unless the arm reports its own (`--core-sha`). A `stamp.json` (`git_sha`, `core_sha`) in `--repo` stands in for git: the owner kit's run root is no checkout. A device lane replaces host fields with `--set` (hw_model, display).

## What the summary reads besides the run lines

- **Arms:** `<results>/arms`, else `arms/` beside the results directory (the fixtures carry their own). Every arm has a cell for every KPI of its lanes: runtime KPIs agent and owner (Mac) or phone (iPhone), cost KPIs agent, VoiceOver owner or phone, blind rating owner; a hello twin runtime KPIs, size, build time and LOC only. A cell nothing fed is "pending" with the reason.
- **over_twin:** a runtime cell's median minus its twin's (`hello_of`), same lane, both "ok". Twins are in no comparison.
- **change-cost:** run lines of `scripts/kpi-change.sh` from `results/change/<dir>.json`; value = lines, samples [files, lines, minutes] (the cell's `detail`).
- **hot-reload:** the arm file's `hot_reload`: seconds measured by hand, or `"none"` ("ok" without a value); no key is "pending".
- **voiceover:** automatic items from `<campaign>/<lane>/a11y/<arm>.json`, else from the recorded run's samples (an explicit mark stands); manual items from `rating/voiceover.json`, the same in every lane of the arm. Value = items that pass of both; "ok" only with all 12 and all 8 judged. The owner kit lists Mac arms only, so an iPhone cell stays "pending".
- **blind-rating:** `rating/ratings.json` counted with `rating/rating-key.json`: wins, ties and losses per criterion in `detail`, no single value (PROTOCOL.md section 6: no composite score), so no comparison. Repeats count only toward `rating_agreement`.

## Rules

- `unsafe` only in `src/sys.rs`, every block with a `// SAFETY:` line. Everything else is safe and testable without the host.
- Parsers of host command output (`parse.rs`) have fixtures in their tests; gates run through the `Host` port with a fake in the tests.
- No host, device or private repo names in code, fixtures or docs.
