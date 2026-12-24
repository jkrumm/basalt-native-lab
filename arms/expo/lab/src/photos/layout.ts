// The grid's geometry and the header search, pure so they are tested without the app.

/** Smallest cell edge and the gap between cells, in points. */
export const CELL_MIN = 96;
export const GAP = 2;

/** P1: as many columns of at least `CELL_MIN` points as the width holds. */
export function columnsFor(width: number): number {
  return Math.max(1, Math.floor((width + GAP) / (CELL_MIN + GAP)));
}

export function matches(photo: { title: string; author: string }, query: string): boolean {
  const needle = query.toLocaleLowerCase();
  return photo.title.toLocaleLowerCase().includes(needle) || photo.author.toLocaleLowerCase().includes(needle);
}
