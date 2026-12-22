# Reader corpus

## chapters/

Chapters 0 to 7 of _The Rust Programming Language_ (rust-lang/book, licensed MIT or Apache-2.0, at your option; copyright
The Rust Project Developers), taken whole in book order from commit `c976903459e37407cfa6964530ea3469957b3549` of
https://github.com/rust-lang/book (`src/ch00-00-introduction.md` to `src/ch07-05-separating-modules-into-different-files.md`).
The text is 51,189 words by `wc -w` over the 30 files; the target is 45,000 to 55,000, ended on a chapter boundary.

Changes from the source, made so the files read as plain Markdown without mdBook:

- `{{#include}}` and `{{#rustdoc_include}}` directives are replaced by the listing file they name (with the line range or
  anchor, anchor comments removed).
- `<Listing number caption file-name>` becomes a bold `Listing N-M: caption` line; `</Listing>` is dropped.
- `<span class="filename">` becomes bold text and `<span class="caption">` italic text; `<kbd>` becomes inline code;
  `<sup>` becomes `^`; `<img>` becomes an italic figure line carrying its alt text; HTML comments and empty anchors are dropped.
- The link in `chapters/ch04-03-slices.md` to chapter 8 is unlinked (the word kept), since chapter 8 is not in this corpus.

The licences of the book are in https://github.com/rust-lang/book/blob/c976903459e37407cfa6964530ea3469957b3549/LICENSE-MIT
and `LICENSE-APACHE` of the same commit.

## series.csv

365 daily rows, 2026-01-01 to 2026-12-31, header `date,value`. Generated, not sourced: a bounded random walk on
splitmix64 seeded 20261221. The walk starts at 100.00; each day the value moves by (draw mod 801) - 400 hundredths and is
clamped to 20.00 to 200.00.
