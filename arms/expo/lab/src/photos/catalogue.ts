// The catalogue as the grid and the viewer share it: read once, filtered by the header search.
import { useSyncExternalStore } from 'react';

import type { Photo } from '../core';
import { port, thumbPath } from '../port';
import { matches } from './layout';
import { createThumbs } from './thumbs';

/** Above every photo's long edge: the core never upscales, so this is the photo at its own pixels. */
export const ORIGINAL = 16_384;

let all: Photo[] | undefined;
let visible: Photo[] | undefined;
let query = '';
const listeners = new Set<() => void>();

function catalogue(): Photo[] {
  return (all ??= port.lab ? port.lab.cataloguePage(0, port.lab.photoCount()) : []);
}

function read(): Photo[] {
  return (visible ??= query ? catalogue().filter((photo) => matches(photo, query)) : catalogue());
}

/** Width over height of each photo whose thumbnail has loaded: the catalogue holds no sizes. */
export const aspects = new Map<string, number>();

export function search(next: string) {
  if (next === query) return;
  query = next;
  visible = undefined;
  listeners.forEach((listener) => listener());
}

const subscribe = (listener: () => void) => {
  listeners.add(listener);
  return () => void listeners.delete(listener);
};

export function useVisiblePhotos(): Photo[] {
  return useSyncExternalStore(subscribe, read);
}

export function photoById(id: string): Photo | undefined {
  return catalogue().find((photo) => photo.id === id);
}

/** The core's thumbnail files as URIs. A photo whose file cannot be read stays blank. */
export const thumbs = createThumbs(async (id, px) => {
  if (!port.lab) return undefined;
  return `file://${encodeURI(await thumbPath(id, px))}`;
});

/** The grid's thumbnail of each photo it has asked for: the viewer shows it until the photo itself is there. */
export const gridEdges = new Map<string, number>();
