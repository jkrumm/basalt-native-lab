// Builds dataset/manifest.json and dataset/ATTRIBUTION.md from the Open Images image lists (nl-spike-dataset).
// Run: make dataset-manifest. The kept images are downloaded into LAB_DATASET_DIR, else $BASALT_LAB_HOME/dataset/images.
import { mkdir, unlink } from "node:fs/promises";
import { join } from "node:path";
import {
  CONCURRENCY,
  COUNT,
  LICENCE,
  attributionPath,
  csvDir,
  download,
  imagesDir,
  localPath,
  manifestPath,
  parseCsv,
  pool,
  sha256,
  writeAtomic,
  type Image,
  type Manifest,
} from "./lib";

const BASE = "https://storage.googleapis.com/openimages/2018_04";
// The plan names train/train-images-with-rotation.csv; that object answers 403 to anonymous readers (checked 2026-12-21).
// The boxable train list is the one the Open Images download page links.
const CSV_URLS: [string, string][] = [
  ["train", BASE + "/train/train-images-boxable-with-rotation.csv"],
  ["validation", BASE + "/validation/validation-images-with-rotation.csv"],
  ["test", BASE + "/test/test-images-with-rotation.csv"],
];
// CVDF mirror named on the Open Images download page: <subset>/<ImageID>.jpg
const CVDF = "https://open-images-dataset.s3.amazonaws.com";
const PROBE = 500;
const PROBE_FAIL_LIMIT = 0.1;
const BATCH = 16;
const REQUIRED = ["ImageID", "Subset", "OriginalURL", "OriginalLandingURL", "License", "AuthorProfileURL", "Author", "Title"];

interface Candidate {
  id: string;
  originalUrl: string;
  cvdfUrl: string;
  key: string;
  author: string;
  authorUrl: string;
  landingUrl: string;
  title: string;
}

interface Got {
  url: string;
  sha256: string;
  bytes: number;
}

async function loadCsv(args: { name: string; url: string }): Promise<string> {
  const path = join(csvDir, args.name + ".csv");
  const cached = Bun.file(path);
  if (await cached.exists()) return cached.text();
  const buf = await download(args.url, 300_000);
  await writeAtomic(path, buf);
  return buf.toString("utf8");
}

async function candidates(): Promise<Candidate[]> {
  const seen = new Set<string>();
  const out: Candidate[] = [];
  for (const [name, url] of CSV_URLS) {
    const text = await loadCsv({ name, url });
    const col = new Map<string, number>();
    let rows = 0;
    for (const row of parseCsv(text)) {
      if (col.size === 0) {
        row.forEach((h, i) => col.set(h, i));
        const missing = REQUIRED.filter((h) => !col.has(h));
        if (missing.length > 0) throw new Error(name + " CSV lacks " + missing.join(", "));
        continue;
      }
      if (row.length < col.size) continue;
      rows++;
      const f = (h: string): string => row[col.get(h) as number] ?? "";
      if (f("License") !== LICENCE) continue;
      const id = f("ImageID");
      if (id === "" || seen.has(id)) continue;
      seen.add(id);
      const originalUrl = f("OriginalURL");
      if (originalUrl === "") continue;
      out.push({
        id,
        originalUrl,
        cvdfUrl: CVDF + "/" + f("Subset") + "/" + id + ".jpg",
        key: sha256(Buffer.from(id)),
        author: f("Author"),
        authorUrl: f("AuthorProfileURL"),
        landingUrl: f("OriginalLandingURL"),
        title: f("Title"),
      });
    }
    console.log(name + ": " + rows + " rows");
  }
  out.sort((a, b) => (a.key < b.key ? -1 : a.key > b.key ? 1 : 0));
  return out;
}

// A download that succeeds is kept. Every file is fetched in this run: a file on disk is never trusted to match a url.
// Each file is anchored by the sha256 recorded here.
const written: string[] = [];

async function acquire(args: { c: Candidate; url: string }): Promise<Got | null> {
  let buf: Buffer;
  try {
    buf = await download(args.url);
  } catch {
    return null;
  }
  await writeAtomic(localPath(args.c.id), buf);
  written.push(args.c.id);
  return { url: args.url, sha256: sha256(buf), bytes: buf.length };
}

function median(sorted: number[]): number {
  const mid = Math.floor(sorted.length / 2);
  return sorted.length % 2 === 0 ? ((sorted[mid - 1] as number) + (sorted[mid] as number)) / 2 : (sorted[mid] as number);
}

function attribution(images: Image[]): string {
  const clean = (s: string): string => s.replace(/\s+/g, " ").trim() || "unknown";
  const lines = images.map(
    (i) => "- " + i.id + ': "' + clean(i.title) + '" by ' + clean(i.author) + ". Source: " + clean(i.landingUrl) + ". Licence: " + i.licence,
  );
  return [
    "# Attribution",
    "",
    "Each photo is from Open Images (Google, 2018_04 image lists), licensed CC BY 2.0. One line per image, in id order.",
    "",
    ...lines,
    "",
  ].join("\n");
}

async function main(): Promise<void> {
  await mkdir(imagesDir, { recursive: true });
  await mkdir(csvDir, { recursive: true });
  const cands = await candidates();
  console.log("candidates with licence " + LICENCE + ": " + cands.length);

  // The first PROBE candidates, fetched from OriginalURL, decide the source for the whole run.
  const probe = cands.slice(0, PROBE);
  const probeGot = await pool(probe, CONCURRENCY, (c) => acquire({ c, url: c.originalUrl }));
  const got = new Map<string, Got>();
  const probeFailed = new Set<string>();
  probe.forEach((c, i) => {
    const g = probeGot[i];
    if (g) got.set(c.id, g);
    else probeFailed.add(c.id);
  });
  const failedFirst = probeFailed.size;
  const source = failedFirst / PROBE > PROBE_FAIL_LIMIT ? "cvdf" : "original";
  console.log("probe: " + failedFirst + "/" + PROBE + " failed on OriginalURL, source " + source);

  const kept: { c: Candidate; g: Got }[] = [];
  let idx = 0;
  while (kept.length < COUNT && idx < cands.length) {
    const batch = cands.slice(idx, idx + BATCH);
    idx += batch.length;
    const results = await pool(batch, CONCURRENCY, async (c) => {
      // A probe success is reused only when its url is the run's source; a CVDF run re-fetches those from CVDF.
      const done = source === "original" ? got.get(c.id) : undefined;
      if (done) return done;
      if (probeFailed.has(c.id) && source === "original") return null;
      return acquire({ c, url: source === "original" ? c.originalUrl : c.cvdfUrl });
    });
    for (let i = 0; i < batch.length && kept.length < COUNT; i++) {
      const g = results[i];
      if (g) kept.push({ c: batch[i] as Candidate, g });
    }
    console.log("kept " + kept.length + "/" + COUNT + " after " + idx + " candidates");
  }
  if (kept.length < COUNT) throw new Error("only " + kept.length + " of " + COUNT + " candidates passed");

  const keptIds = new Set(kept.map((k) => k.c.id));
  let extra = 0;
  for (const id of written) {
    if (keptIds.has(id)) continue;
    await unlink(localPath(id)).catch(() => undefined);
    extra++;
  }

  const images: Image[] = kept
    .map(({ c, g }) => ({
      id: c.id,
      url: g.url,
      sha256: g.sha256,
      bytes: g.bytes,
      author: c.author,
      authorUrl: c.authorUrl,
      landingUrl: c.landingUrl,
      licence: LICENCE,
      title: c.title,
    }))
    .sort((a, b) => (a.id < b.id ? -1 : a.id > b.id ? 1 : 0));
  const totalBytes = images.reduce((s, i) => s + i.bytes, 0);
  const manifest: Manifest = { count: images.length, totalBytes, images };
  await Bun.write(manifestPath, JSON.stringify(manifest, null, 2) + "\n");
  await Bun.write(attributionPath, attribution(images));

  const sizes = images.map((i) => i.bytes).sort((a, b) => a - b);
  console.log(
    JSON.stringify({
      count: images.length,
      total_mib: Number((totalBytes / 1048576).toFixed(1)),
      median_kib: Number((median(sizes) / 1024).toFixed(1)),
      failed_first_500: failedFirst,
      source,
      candidates: cands.length,
      written_then_dropped: extra,
      non_jpg_url: images.filter((i) => !i.url.toLowerCase().endsWith(".jpg")).length,
    }),
  );
}

main().catch((e: unknown) => {
  console.error(e);
  process.exit(1);
});
