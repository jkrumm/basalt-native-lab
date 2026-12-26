# lab-ffi: the shared core for Swift and React Native

`core/ffi` gives the lab's Swift and React Native apps the same shared Rust core through one object, `Core`, with plain synchronous calls. The `lab-ffi` crate generates the Swift package `LabCore` (`core/ffi/swift`) and the npm package `react-native-lab-core` (`core/ffi/rn`); generated files are not in git, so run `make ffi-xcframework` or `make ffi-rn` before building an app. Every integer fits 32 bits, so JavaScript gets `number`, never `bigint`.

The dataset directory holds `manifest.json`, `images/<id>.jpg` and `reader/` (the repo's `dataset/reader`). `Core.open` seeds an empty database from the manifest. It fails with a `Dataset` error if the manifest is missing or the database was seeded from another one. To reset (`--lab-reset`), delete the database file, its `-wal` and `-shm` files and the cache directory before calling `Core.open`.

You may call every method from any thread, but call `thumbPath` off the main thread, because it decodes on the calling thread when the thumbnail is not cached. Thumbnails cross as file paths; a photo's original is `images/<id>.jpg`.

## Swift

Add `core/ffi/swift` as a package dependency and use the product `LabCore`.

```swift
import LabCore

let core = try Core.open(dbPath: db.path, datasetDir: dataset.path, cacheDir: thumbs.path)
let page = try core.cataloguePage(offset: 0, limit: 200)
let file = try core.thumbPath(id: page[0].id, pixelSize: 320)
try core.setCardEstimate(id: 1, estimate: 8)
try core.setCardDue(id: 1, due: "2027-01-05") // a calendar day, or nil to clear it
core.signpostReady(screen: .photos)
```

## React Native

Add `core/ffi/rn` as a `file:` dependency; autolinking finds the pod `LabCore`.

```ts
import { Core, CoreError, CoreError_Tags, Screen } from 'react-native-lab-core';

const core = Core.open(dbPath, datasetDir, cacheDir);
const page = core.cataloguePage(0, 200);
const file = core.thumbPath(page[0].id, 320);
try {
  core.setCardEstimate(1, 14);
} catch (e) {
  if (CoreError.instanceOf(e) && e.tag === CoreError_Tags.InvalidEstimate) console.log(e.message);
}
core.signpostReady(Screen.Photos);
```
