// Checks the manifest and every manifest image on disk: size, sha256 and licence (nl-spike-dataset).
// Run: make dataset-verify. Exits 1 on any mismatch.
import { CONCURRENCY, LICENCE, localPath, pool, readManifest, sha256 } from "./lib";

async function main(): Promise<void> {
  const manifest = await readManifest();
  const problems: string[] = [];
  if (manifest.count !== manifest.images.length) problems.push("count " + manifest.count + " but " + manifest.images.length + " images");
  const sum = manifest.images.reduce((s, i) => s + i.bytes, 0);
  if (sum !== manifest.totalBytes) problems.push("totalBytes " + manifest.totalBytes + " but images sum to " + sum);
  if (new Set(manifest.images.map((i) => i.id)).size !== manifest.images.length) problems.push("duplicate ids");

  await pool(manifest.images, CONCURRENCY, async (img) => {
    if (img.licence !== LICENCE) {
      problems.push(img.id + ": licence is " + img.licence);
      return;
    }
    const file = Bun.file(localPath(img.id));
    if (!(await file.exists())) {
      problems.push(img.id + ": missing");
      return;
    }
    const buf = new Uint8Array(await file.arrayBuffer());
    if (buf.length !== img.bytes) {
      problems.push(img.id + ": " + buf.length + " bytes, manifest says " + img.bytes);
      return;
    }
    if (sha256(buf) !== img.sha256) problems.push(img.id + ": sha256 mismatch");
  });

  console.log("verify: " + manifest.images.length + " images, " + problems.length + " problems");
  for (const p of problems.slice(0, 20)) console.log("  " + p);
  process.exit(problems.length > 0 ? 1 : 0);
}

main();
