# tokens: agent notes

`tokens/dtcg/` is basalt-ui's DTCG export, committed, from the exact basalt-ui in `tokens/package.json`; `make tokens` re-exports it (network)
and rebuilds `tokens/out/` with the lab's own builders (`tokens/build.ts`, `tokens/src/`: no Style Dictionary, no Terrazzo, no CSS
parsing): `swift/BasaltTokens.swift` (dynamic NSColor and UIColor, accent presets, scalars), `uniwind/themes.css` (one
`@variant` per set) and `themes.json` (what `core/theme` embeds). Never edit `tokens/out/` or `tokens/dtcg/` by hand: `make
tokens-check` rebuilds from the committed export in a temp dir and fails naming the file that differs; `make tokens-export-check` does the same
for the export against the pinned basalt-ui. Four sets ship (light, dark, light-contrast, dark-contrast), all from the export, none `pending`.
`USE_CONTRAST` false in `tokens/build.ts` is the fallback: it turns the two contrast sets into `pending` copies of light and dark. A gap in the export is
filed on basalt-ui, never patched here. Checks: `make tokens-check tokens-test` (both in `check-fast`).
