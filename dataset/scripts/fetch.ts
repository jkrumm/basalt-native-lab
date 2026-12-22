// Downloads the manifest's images that are missing from disk and checks each sha256 (nl-spike-dataset).
// Run: make dataset-fetch. Existing files are left to make dataset-verify.
import { copyFile, mkdir } from "node:fs/promises";
import { join } from "node:path";
import { CONCURRENCY, download, imagesDir, localPath, manifestPath, pool, readManifest, sha256, writeAtomic, type Image } from "./lib";

async function main(): Promise<void> {
  const manifest = await readManifest();
  await mkdir(imagesDir, { recursive: true });
  // The manifest goes beside the images: an app launched with no environment seeds its catalogue from it. A named
  // LAB_DATASET_DIR gets a copy inside it too, so that the directory says what it holds.
  await copyFile(manifestPath, join(imagesDir, "..", "manifest.json"));
  if (process.env.LAB_DATASET_DIR) await copyFile(manifestPath, join(imagesDir, "manifest.json"));
  const present = await pool(manifest.images, CONCURRENCY, (img) => Bun.file(localPath(img.id)).exists());
  const missing: Image[] = manifest.images.filter((_, i) => !present[i]);
  const problems: string[] = [];
  let fetched = 0;
  await pool(missing, CONCURRENCY, async (img) => {
    try {
      const buf = await download(img.url);
      if (buf.length !== img.bytes || sha256(buf) !== img.sha256) {
        problems.push(img.id + ": bytes or sha256 differ from the manifest");
        return;
      }
      await writeAtomic(localPath(img.id), buf);
      fetched++;
    } catch (e) {
      problems.push(img.id + ": " + (e instanceof Error ? e.message : String(e)));
    }
  });
  console.log("fetch: " + (manifest.images.length - missing.length) + " present, " + fetched + " downloaded, " + problems.length + " failed");
  for (const p of problems.slice(0, 20)) console.log("  " + p);
  process.exit(problems.length > 0 ? 1 : 0);
}

main();
