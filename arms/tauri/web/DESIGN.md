# lab-tauri-web — Design

> Seeded by `basalt-ui init`, then yours: `sync` never rewrites it and no version is stamped here
> (run `basalt-ui doctor` for the version). It records this app's intent and its narrow deltas; the law is in
> the `basalt-*` rules the `AGENTS.md` block points at. The managed `AGENTS.md` block states the precedence once and does not
> import this file, so an agent reads it by name before it designs a screen.

## Identity

lab-tauri-web inherits the basalt-ui identity. Every color is derived by `basalt-ui tokens:css` from
the flags recorded in `.basalt/manifest.json`, so this region names no value. Silence means "the defaults, unchanged".

- **Accent hue:** blue (one accent, spent where a decision turns on it)
- **Palette flags:** none set. Record a non-default `--accent`, `--neutral`, `--vibrancy` or `--accents` here, with its reason.
- **Density:** the `data-density` default (`dense`, `normal` or `comfortable`) if not `normal`, with its reason. Radius has no knob and the three faces ship in `fonts.css`.
- **Instead of:** what the reader uses today, named: a product, a stack of tools, nothing.
- **Their words:** how that reader says the job, quoted from a source.
- **Taken:** the angle this product takes that the alternative does not, in one line.
- **checked:** the date each field above was last checked against its source.
- **References:** shelf ids, rows of the repo root's `docs/design/shelf.md`, that a person picked for this look.

A person's verdicts on this product's look and words are in `docs/design/verdicts.md` beside this file, which the first sitting creates: one row per point with where it is, his words, what is true now, its status, the change and a crop. No agent writes a rule from one note.

## Direction

Basalt Lab is a fixed-spec comparison fixture (docs/SPEC.md), not a product: this arm draws the shared spec on the stock basalt-ui identity, with no palette flag and no deviation, so the other arms are measured against the defaults. The owner's verdicts on its look, once he gives them, go in `docs/design/verdicts.md`.

## Series

The color of a metric is authored once, as a `{ light, dark }` pair under `series.<group>.<key>` in
src/basalt.tokens.ts; a chart takes the pair, an HTML mark `groupTokens('<group>', …)`'s variable. A
series earns a hue for a trend, a status or a split a reader must tell apart; the rest stay neutral.

| Series     | Key | Why it earned a hue |
| ---------- | --- | ------------------- |
| reader     | value | The Reader chart's one line: a trend. |

## Deviations

A deviation only narrows a default (a smaller set, a stricter limit) and carries its reason on the
same line, set off by " — ", " -- ", " because " or "reason:" (`- no dark charts — print needs light`). A deviation that widens the law is an eject or a waiver, recorded where it lives.

- _none yet_
