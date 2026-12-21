# Dataset spike

Decided 2026-12-21 (nl-spike-dataset). Built with `make dataset-manifest`; checked with `make dataset-fetch` and `make dataset-verify`.

## Result

| Measure | Value |
|-|-|
| total_mib | 3020.5 (3,167,254,720 bytes, 10,000 photos) |
| median_kib | 247.5 |
| failed_first_500 | 304 of the first 500 candidates failed on OriginalURL |
| source used | CVDF mirror for the run; 9,804 files from CVDF, 196 from OriginalURL (the probe's successes) |

The row's result that came true: total_mib is over 1536, so the three iPhone apps share one App Group container, nl-swift-ios-shell raises the portal Errand for the group, and the other two shells wait on it.

## Inputs

- Candidates: 1,910,098 rows with the licence https://creativecommons.org/licenses/by/2.0/ across the three image lists (train 1,743,042 rows, validation 41,620, test 125,436 in all).
- Order: sha256 of ImageID, ascending. Kept: the first 10,000 that download.

## Deviations from the row

- Train list: `train/train-images-boxable-with-rotation.csv`. The row's `train-images-with-rotation.csv` answers 403 to anonymous readers.
- No digest gate: OriginalMD5 matched none of the six sampled validation photos from either source, and the CVDF copies are smaller than OriginalSize. Each file is anchored by the sha256 recorded when it was downloaded. Owner direction was asked on 2026-12-21; the default, keep every download, was taken.
- Source: 304 of the first 500 OriginalURL fetches failed (HTTP 429, 404, network), over the 10 % limit, so the run used CVDF. The 429s point at the rate of 8 parallel requests to Flickr.

## Checks

- `make dataset-verify`: 10,000 images, 0 problems.
- Two files deleted, `make dataset-fetch` downloaded them back, verify clean.
- One byte flipped in one file: verify reports the sha256 mismatch and exits 1 (make itself exits 2 when a recipe fails).
