# Native Shell arm: agent notes

Read before you edit anything under `arms/nsh/`. nsh is younger than your training: clone the tag in `pin.toml` outside the
repo and read `website/docs/` (`coding-guides.md` first) before using an API. What it can do per SPEC item:
`docs/spikes/nsh.md`. Test with `make nsh-test`; no `make check` tier runs it (`arm-nsh.yml` does on a push), so run it after a change here or
to the core's API.

## The bridge

`ext/lab-nsh` is the one way TSX reaches the core; `hello/` imports it by path. One module per area, with `core/ffi`'s
names in camel case: `Library`, `Photos`, `Board`, `Reader`, `Theme`; `Lab` holds the signposts and probes.

- `await Library.open(dbPath, datasetDir, cacheDir)` comes before every other call but `Theme` and `Lab`.
- A call that touches a file is `async` and runs on a worker, never on the engine or main thread. Keep new ones so. The one
  exception is `Lab.photoCount`, which seeds on the calling thread for the hello: the app never calls it.
- `Photos.thumbPath` runs one decode per core at once, the width of the pool arms/swift decodes on. Waiting calls are served
  in call order and cannot be cancelled, so serving visible cells before the overscan is the Photos screen's work.
- Two writes in flight may land in either order: await a board write before the call that depends on it.
