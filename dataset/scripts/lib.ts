// Shared by the dataset scripts (nl-spike-dataset). Bun, no dependencies.
import { createHash } from "node:crypto";
import { rename } from "node:fs/promises";
import { homedir } from "node:os";
import { join } from "node:path";

export const LICENCE = "https://creativecommons.org/licenses/by/2.0/";
export const COUNT = 10_000;
export const CONCURRENCY = 8;
export const RETRIES = 3;
const USER_AGENT = "basalt-native-lab-dataset/1.0";

export interface Image {
  id: string;
  url: string;
  sha256: string;
  bytes: number;
  author: string;
  authorUrl: string;
  landingUrl: string;
  licence: string;
  title: string;
}

export interface Manifest {
  count: number;
  totalBytes: number;
  images: Image[];
}

export const manifestPath = join(import.meta.dir, "..", "manifest.json");
export const attributionPath = join(import.meta.dir, "..", "ATTRIBUTION.md");
export const labHome = process.env.BASALT_LAB_HOME || join(homedir(), "BasaltLab");
export const imagesDir = process.env.LAB_DATASET_DIR || join(labHome, "dataset", "images");
export const csvDir = join(labHome, "dataset", "csv");

// Every image is stored as <ImageID>.jpg; the Open Images lists name JPEG originals.
export function localPath(id: string): string {
  return join(imagesDir, id + ".jpg");
}

export function sha256(buf: Uint8Array): string {
  return createHash("sha256").update(buf).digest("hex");
}

export async function readManifest(): Promise<Manifest> {
  return (await Bun.file(manifestPath).json()) as Manifest;
}

export async function pool<T, R>(items: readonly T[], n: number, fn: (item: T) => Promise<R>): Promise<R[]> {
  const out = new Array<R>(items.length);
  let next = 0;
  const worker = async () => {
    while (next < items.length) {
      const i = next++;
      out[i] = await fn(items[i] as T);
    }
  };
  await Promise.all(Array.from({ length: Math.min(n, items.length) }, worker));
  return out;
}

// Retries network errors, timeouts, 408, 429 and 5xx: three retries with 1 s, 2 s, 4 s back-off.
// Any other status (a dead link) is final at once.
export async function download(url: string, timeoutMs = 60_000): Promise<Buffer> {
  let last: unknown = new Error("no attempt for " + url);
  for (let attempt = 0; attempt <= RETRIES; attempt++) {
    if (attempt > 0) await Bun.sleep(1000 * 2 ** (attempt - 1));
    let res: Response;
    try {
      res = await fetch(url, {
        headers: { "user-agent": USER_AGENT },
        signal: AbortSignal.timeout(timeoutMs),
      });
    } catch (e) {
      last = e;
      continue;
    }
    if (res.ok) {
      try {
        return Buffer.from(await res.arrayBuffer());
      } catch (e) {
        last = e;
        continue;
      }
    }
    await res.body?.cancel();
    last = new Error("HTTP " + res.status + " for " + url);
    if (res.status !== 408 && res.status !== 429 && res.status < 500) break;
  }
  throw last;
}

export async function writeAtomic(path: string, buf: Uint8Array): Promise<void> {
  const tmp = path + ".part";
  await Bun.write(tmp, buf);
  await rename(tmp, path);
}

// RFC 4180: quoted fields may hold commas, doubled quotes and line breaks. Fields are sliced from the text, not built per character.
export function* parseCsv(text: string): Generator<string[]> {
  const n = text.length;
  let row: string[] = [];
  let i = 0;
  for (;;) {
    const field = readField(text, i);
    row.push(field.value);
    i = field.end;
    if (i < n && text[i] !== "\n" && text[i] !== "\r") {
      i++;
      continue;
    }
    if (i < n) {
      if (text[i] === "\r" && text[i + 1] === "\n") i++;
      i++;
    }
    yield row;
    row = [];
    if (i >= n) return;
  }
}

function readField(text: string, start: number): { value: string; end: number } {
  const n = text.length;
  if (text[start] !== '"') {
    let end = start;
    while (end < n && text[end] !== "," && text[end] !== "\n" && text[end] !== "\r") end++;
    return { value: text.slice(start, end), end };
  }
  let value = "";
  let from = start + 1;
  let i = from;
  for (;;) {
    if (i >= n) return { value: value + text.slice(from, n), end: n };
    if (text[i] !== '"') {
      i++;
      continue;
    }
    if (text[i + 1] === '"') {
      value += text.slice(from, i) + '"';
      i += 2;
      from = i;
      continue;
    }
    return { value: value + text.slice(from, i), end: i + 1 };
  }
}
