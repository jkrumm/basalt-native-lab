// Where a finger is on the board. Every card row has one height, so a position is arithmetic and needs no measuring.
import type { Card } from '../core';

/** A column's title bar. */
export const HEADER = 40;
/** A card and the gap under it. */
export const ROW = 112;
export const CARD = ROW - 8;
/** The columns a page holds: the next one stays in sight, so a card can be dragged to it. */
export const PER_PAGE = 2;

export interface Point {
  x: number;
  y: number;
}

export interface Scroll {
  /** The pager's offset. */
  x: number;
  /** Each column's offset, by column index. */
  y: readonly number[];
}

export function columnAt(point: Point, scroll: Scroll, width: number, count: number): number {
  return Math.max(0, Math.min(count - 1, Math.floor((point.x + scroll.x) / width)));
}

/** The row under the point in that column; negative above the first card. */
export function rowAt(point: Point, scroll: Scroll, column: number): number {
  return Math.floor((point.y - HEADER + (scroll.y[column] ?? 0)) / ROW);
}

/**
 * The position a card takes when it is dropped on row `row` of the shown cards: the place of the card shown there, or
 * the end. `all` is the column, `shown` what the search field leaves of it; the position counts `all` without the card.
 */
export function dropPosition(all: readonly Card[], shown: readonly Card[], dragged: number, row: number): number {
  const rest = all.filter((c) => c.id !== dragged);
  const visible = shown.filter((c) => c.id !== dragged);
  const at = Math.max(0, row);
  const target = visible[at] ?? undefined;
  if (target) return rest.findIndex((c) => c.id === target.id);
  const last = visible.at(-1);
  return last ? rest.findIndex((c) => c.id === last.id) + 1 : rest.length;
}

/**
 * The shown row the drop line is drawn above. The dragged card stays in the list during a drag, so dropping further down
 * its own column lands below the card under the finger.
 */
export function lineRow(all: readonly Card[], shown: readonly Card[], dragged: number, row: number): number {
  const next = all.filter((c) => c.id !== dragged)[dropPosition(all, shown, dragged, row)];
  const at = next ? shown.findIndex((c) => c.id === next.id) : -1;
  if (at >= 0) return at;
  // The card after the drop is hidden by the search field: the line follows the last card it shows.
  const last = shown.filter((c) => c.id !== dragged).at(-1);
  return last ? shown.findIndex((c) => c.id === last.id) + 1 : 0;
}
