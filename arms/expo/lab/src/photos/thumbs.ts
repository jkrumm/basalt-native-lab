// Thumbnail paths, resolved off the JavaScript thread. A few calls run at a time and a visible cell's goes first, so the
// list's overscan waits. A cell that moves on cancels: it never gets the answer to an earlier photo. Pure: tested without
// the app.

/** How many thumbnails are asked for at once. */
export const IN_FLIGHT = 4;

/** The longer edge in device pixels of a box `points` wide, rounded up (spec/comparability.md). */
export function edge(points: number, scale: number): number {
  // The product of two floats may sit a hair above the whole number it stands for.
  return Math.ceil(points * scale - 1e-6);
}

interface Want {
  done: (uri: string | undefined) => void;
  visible: () => boolean;
}

export function createThumbs(resolve: (id: string, px: number) => Promise<string | undefined>, limit = IN_FLIGHT) {
  const uris = new Map<string, string>();
  const waiting = new Map<string, { id: string; px: number; wants: Set<Want> }>();
  const running = new Map<string, Set<Want>>();

  const pump = () => {
    while (running.size < limit && waiting.size) {
      const jobs = [...waiting];
      const [key, job] = jobs.find(([, { wants }]) => [...wants].some((want) => want.visible())) ?? jobs[0]!;
      waiting.delete(key);
      running.set(key, job.wants);
      const settle = (uri: string | undefined) => {
        running.delete(key);
        if (uri !== undefined) uris.set(key, uri);
        for (const want of job.wants) want.done(uri);
        pump();
      };
      resolve(job.id, job.px).then(settle, (error) => {
        console.error(`lab: ${job.id}: ${String(error)}`);
        settle(undefined);
      });
    }
  };

  return {
    /** The URI already resolved, so a cell seen before shows it in its first frame. */
    peek: (id: string, px: number) => uris.get(`${id}@${px}`),
    /** Calls `done` once with the URI, never after the returned cancel. */
    request(id: string, px: number, done: Want['done'], visible: Want['visible'] = () => true): () => void {
      const key = `${id}@${px}`;
      const want = { done, visible };
      let wants = running.get(key) ?? waiting.get(key)?.wants;
      if (!wants) {
        wants = new Set();
        waiting.set(key, { id, px, wants });
      }
      wants.add(want);
      pump();
      return () => {
        wants.delete(want);
        // Only the job this want belongs to: after a failure the same key may wait again.
        if (!wants.size && waiting.get(key)?.wants === wants) waiting.delete(key);
      };
    },
  };
}
