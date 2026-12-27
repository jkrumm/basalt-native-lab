// The catalogue, the selection and what the viewer shows. Module state: a visit to another screen keeps it.
import { computed, platform, signal } from "nsh";
import { Lab, type Photo, Photos } from "lab-nsh";
import { onSearch, query, react } from "./store";

export type { Photo };

export const catalogue = signal<Photo[] | null>(null);
export const failure = signal<string | null>(null);

let loading = false;
/** Reads the whole catalogue once, on a worker. */
export function loadCatalogue(): void {
  if (loading) return;
  loading = true;
  failure.set(null);
  Photos.catalogueCount()
    .then((count) => Photos.cataloguePage(0, count))
    .then((photos) => catalogue.set(photos))
    .catch((error: Error) => {
      loading = false;
      console.error("lab: catalogue:", error.message);
      failure.set(error.message);
    });
}

/** Case and accents aside, as the localizedStandardContains of arms/swift compares. */
const fold = (text: string) => text.normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase();

/** Each photo's title and author, folded once for all searches; the search field takes no line break. */
const folded = computed(() => (catalogue() ?? []).map((photo) => fold(`${photo.title}\n${photo.author}`)));

/** The photos the search field leaves, in catalogue order. */
export const visible = computed((): Photo[] => {
  const all = catalogue() ?? [];
  const text = fold(query());
  if (!text) return all;
  const hay = folded();
  return all.filter((_, index) => hay[index].includes(text));
});

export const positions = computed(() => new Map(visible().map((photo, index) => [photo.id, index])));

export const selection = signal<ReadonlySet<string>>(new Set<string>());
/** The photo the viewer, the keys and the info panel are about. */
export const current = signal<string | null>(null);
export const viewing = signal(false);
/** The photo the viewer was opened on: while it is up, this photo's cell has given its thumbnail to the stage. */
export const opened = signal<string | null>(null);
/** The grid's thumbnail size in device pixels, which the stage asks for again to fly with. */
export const cellPx = signal(0);
/** P5 on the iPhone: a tap toggles a photo instead of opening it. */
export const selecting = signal(false);
export const showsInfo = signal(false);

export const currentPhoto = computed((): Photo | undefined => {
  const id = current();
  const at = id === null ? undefined : positions().get(id);
  return at === undefined ? undefined : visible()[at];
});

/** Photos selected by the last change and not yet marked: their ring springs in, a scrolled-back one does not. */
const fresh = new Set<string>();

function select(next: ReadonlySet<string>): void {
  fresh.clear();
  const before = selection();
  for (const id of next) if (!before.has(id)) fresh.add(id);
  selection.set(next);
}

/** Whether `id` became selected just now. Answers once. */
export function takeFresh(id: string): boolean {
  return fresh.delete(id);
}

// A search keeps only what it shows selected or open, as arms/swift does.
onSearch(() => {
  const shown = positions();
  select(new Set([...selection()].filter((id) => shown.has(id))));
  const id = current();
  if (id !== null && !shown.has(id)) {
    current.set(null);
    viewing.set(false);
  }
});

let anchor: string | null = null;

/** A click on the Mac: alone it selects one, with command it toggles, with shift it selects from the last plain click. */
export function click(id: string, keys: { shift: boolean; platform: boolean }): void {
  const from = anchor === null ? undefined : positions().get(anchor);
  const to = positions().get(id);
  if (keys.shift && from !== undefined && to !== undefined) {
    select(new Set(visible().slice(Math.min(from, to), Math.max(from, to) + 1).map((photo) => photo.id)));
  } else if (keys.platform) {
    const next = new Set(selection());
    if (!next.delete(id)) next.add(id);
    select(next);
    anchor = id;
  } else {
    select(new Set([id]));
    anchor = id;
  }
  current.set(id);
}

/** Makes `id` the photo on show. The Mac selects what it shows; the iPhone selects in select mode alone. */
function focus(id: string): void {
  if (platform.desktop) click(id, { shift: false, platform: false });
  else current.set(id);
}

export function toggleSelected(id: string): void {
  const next = new Set(selection());
  if (!next.delete(id)) next.add(id);
  select(next);
}

export function toggleSelecting(): void {
  selecting.set(!selecting());
  select(new Set<string>());
}

export function open(id: string | null = currentPhoto()?.id ?? visible()[0]?.id ?? null): void {
  if (id === null) return;
  // A photo that is part of a selection keeps it.
  if (selection().has(id)) current.set(id);
  else focus(id);
  opened.set(id);
  viewing.set(true);
}

export function close(): void {
  viewing.set(false);
}

/** Counts the requests to toggle fit and 1:1; the stage on the current photo answers. */
export const actualSize = signal(0);
export function toggleActualSize(): void {
  actualSize.set(actualSize() + 1);
}

/** Photos the viewer has drawn and still holds. */
const drawn = new Set<string>();
let awaited: string | null = null;

/** P4: shows another photo. `lab.presented` waits for its image, which may still have to decode. */
export function show(id: string): void {
  if (id === current()) return;
  Lab.beforeReaction();
  focus(id);
  awaited = id;
  if (drawn.has(id)) stamp(id);
}

function stamp(id: string): void {
  if (awaited !== id) return;
  awaited = null;
  Lab.presented();
}

export function photoDrawn(id: string): void {
  drawn.add(id);
  stamp(id);
}

export function photoDropped(id: string): void {
  drawn.delete(id);
}

/** Moves by `delta` photos, stopping at the ends. */
export function step(delta: number): void {
  const list = visible();
  if (!list.length) return;
  const id = current();
  const at = id === null ? undefined : positions().get(id);
  const next = list[at === undefined ? 0 : Math.min(Math.max(at + delta, 0), list.length - 1)].id;
  if (viewing()) show(next);
  else react(() => focus(next));
}
