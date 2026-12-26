// Asks the core for thumbnail files. A core call cannot be cancelled and calls are served in order, so they wait here:
// a cell on screen goes before the overscan, and a cell given another photo drops its request.
import { Photos } from "lab-nsh";

/** Calls in the core at once; the core runs one decode per CPU core and queues the rest. */
const RUNNING = 6;

/** Above every photo's long edge: the core never upscales, so this is the photo at its own pixels. */
export const ORIGINAL = 16_384;

type Done = (src: string | null) => void;

const found = new Map<string, string>();
const waiting = new Map<string, { id: string; px: number; done: Set<Done> }>();
let running = 0;
let reported = false;

/** The photos the grid shows now, set by the grid. */
export const onScreen = new Set<string>();

/** A core file as an image source. */
function source(path: string): string {
  return path.startsWith("/") ? encodeURI(`file://${path}`) : path;
}

function next(): string | undefined {
  for (const [key, { id }] of waiting) if (onScreen.has(id)) return key;
  return waiting.keys().next().value;
}

function pump(): void {
  while (running < RUNNING) {
    const key = next();
    if (key === undefined) return;
    const job = waiting.get(key);
    waiting.delete(key);
    if (!job) return;
    running += 1;
    const finish = (src: string | null) => {
      running -= 1;
      if (src !== null) found.set(key, src);
      for (const done of job.done) done(src);
      pump();
    };
    Photos.thumbPath(job.id, job.px).then(
      (path) => finish(source(path)),
      (error: Error) => {
        // Once: a missing dataset would fail every cell.
        if (!reported) console.warn("lab: thumbnail:", error.message);
        reported = true;
        finish(null);
      },
    );
  }
}

/** Calls `done` with the image source of photo `id` at `px` device pixels. Returns the cancel. */
export function thumb(id: string, px: number, done: Done): () => void {
  const key = `${id}@${px}`;
  const ready = found.get(key);
  if (ready !== undefined) {
    done(ready);
    return () => {};
  }
  let job = waiting.get(key);
  if (!job) {
    job = { id, px, done: new Set() };
    waiting.set(key, job);
  }
  job.done.add(done);
  pump();
  return () => {
    const queued = waiting.get(key);
    queued?.done.delete(done);
    if (queued && !queued.done.size) waiting.delete(key);
  };
}
