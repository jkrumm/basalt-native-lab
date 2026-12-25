// `lab.ready` on the Board waits for the card rows on screen to be laid out, not for the empty columns (spec/comparability.md).
import { PER_PAGE } from './geometry';

/** Whether every column the first page shows has laid out its cards. A column without cards has nothing to wait for. */
export function boardDrawn(
  columns: readonly { id: number }[],
  cards: Record<number, readonly unknown[] | undefined>,
  laidOut: ReadonlySet<number>,
): boolean {
  return columns.slice(0, PER_PAGE).every((column) => !cards[column.id]?.length || laidOut.has(column.id));
}
