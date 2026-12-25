# Change records

What PROTOCOL.md section 2's "change cost" of C1 counts, one record per arm directory in `results/change/<arm>.json`.
`C1_SPEC_CORRECT=true|false scripts/change-record.sh <arm> <base> <head> <started> <green> [fix-sha...]` writes it. A campaign takes it in with
`make kpi-change ARM=<id> CAMPAIGN=<tag>` (every arm of the directory the same record).

| Key | Meaning |
|-|-|
| `arm` | the directory under `arms/` |
| `base` | the commit the change started from |
| `started` | UTC, the lead's first command |
| `green` | UTC, the first green run of the arm's check with C1 complete |
| `head` | the commit of that green |
| `minutes` | `started` to `green`, one decimal. Later work never adds to it |
| `files`, `lines_added`, `lines_removed`, `lines` | `git diff --numstat base head` over the arm's directory, `lines` being added plus removed; a renamed file counts its changed lines |
| `spec_correct_at_green` | true when the first green already met SPEC C1 word for word |
| `fixes` | the later commits that change C1's behaviour or code (review fixes, C1 corrections): `sha`, `files`, `lines_added`, `lines_removed`, `lines` of the arm's directory in that commit |

Tests count. Lock files, generated files (also any whose first three lines say `@generated`), native-project files and
token outputs do not; the script holds the list. Which later commits are fixes is the caller's call.
