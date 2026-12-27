// The board over the core: every change is one core operation (B7), undo and redo step through the core's history (B6).
// TSX holds only what is on screen: the rows as last read, the selection and the text being typed.
import { batch, Notifications, signal } from "nsh";
import { Board, type Card, type Column, Reminders } from "lab-nsh";
import { dayOf, reminders } from "../due";
import { query, react } from "../store";
import { typing } from "../actions";

export type { Card, Column };
export type Direction = "up" | "down" | "left" | "right";

export const columns = signal<Column[]>([]);
export const cards = signal<Record<number, Card[]>>({});
export const loaded = signal(false);
export const selected = signal<number | undefined>(undefined);
export const editing = signal<number | undefined>(undefined);
export const draft = signal("");
/** Which field of the edited card is open. */
export const field = signal<"title" | "estimate">("title");
/** Columns shown sorted by estimate: a view, the core's positions stay. */
const byEstimate = signal<number[]>([]);
/** A card its column is asked to scroll to; the column clears it. */
export const reveal = signal<number | undefined>(undefined);
export const failure = signal<string | null>(null);
/** The card whose due date the date control is open on, and the day it shows. */
export const dueEditing = signal<number | undefined>(undefined);
export const dueDraft = signal("");

let queue: Promise<void> = Promise.resolve();

/** One core call after another: two writes in flight may land in either order (AGENTS.md). */
function enqueue(work: () => Promise<void>): Promise<void> {
  queue = queue.then(work).catch((error: Error) => {
    console.error("board:", error.message);
    failure.set(error.message);
  });
  return queue;
}

/** Reads the named columns again, all of them without ids, and shows them in one frame. */
async function read(ids: number[] = columns().map(({ id }) => id)): Promise<void> {
  const rows = await Promise.all(ids.map((id) => Board.cards(id)));
  react(() => cards.set({ ...cards(), ...Object.fromEntries(ids.map((id, index) => [id, rows[index]])) }));
  await remind();
}

export const allCards = (): Card[] => columns().flatMap(({ id }) => cards()[id] ?? []);

/** Makes the pending notifications those of the cards as they are now (C2). */
async function remind(): Promise<void> {
  await Reminders.sync(reminders(allCards(), new Date()));
}

/** The notifications of the database as it is at launch; the Board's own state stays unread until its screen is up. */
export function remindAtLaunch(): Promise<void> {
  return enqueue(async () => {
    const found = await Board.columns();
    const rows = await Promise.all(found.map(({ id }) => Board.cards(id)));
    await Reminders.sync(reminders(rows.flat(), new Date()));
  });
}

export function load(): Promise<void> {
  return enqueue(async () => {
    const found = await Board.columns();
    const rows = await Promise.all(found.map(({ id }) => Board.cards(id)));
    batch(() => {
      columns.set(found);
      cards.set(Object.fromEntries(found.map(({ id }, index) => [id, rows[index]])));
      loaded.set(true);
    });
    await remind();
  });
}

export function find(id: number | undefined): Card | undefined {
  if (id === undefined) return undefined;
  for (const { id: column } of columns()) {
    const card = cards()[column]?.find((candidate) => candidate.id === id);
    if (card) return card;
  }
  return undefined;
}

/** A column's rows as the toolbar's search text (SH2) and its sort leave them. */
export function shown(column: number): Card[] {
  const rows = cards()[column] ?? [];
  const needle = query().trim().toLocaleLowerCase();
  const found = needle ? rows.filter(({ title }) => title.toLocaleLowerCase().includes(needle)) : rows;
  // Unestimated last; the sort is stable, so the core's order holds within one value.
  return sorted(column) ? [...found].sort((a, b) => (a.estimate ?? 14) - (b.estimate ?? 14)) : found;
}

export const sorted = (column: number) => byEstimate().includes(column);

export function toggleSort(column: number): void {
  react(() => byEstimate.set(sorted(column) ? byEstimate().filter((id) => id !== column) : [...byEstimate(), column]));
}

/** `at` counts the target column as it stands, the moved card included; past its end is its end. */
function place(card: Card, column: number, at: number): Promise<void> {
  const rows = cards()[column] ?? [];
  const same = card.columnId === column;
  const position = Math.max(0, Math.min(same && card.position < at ? at - 1 : at, rows.length - (same ? 1 : 0)));
  if (same && position === card.position) return Promise.resolve();
  return Board.moveCard(card.id, column, position).then(() => read(same ? [column] : [card.columnId, column]));
}

/** B2: before the card `target`, after it, or at the end of `column` without one. */
export function drop(id: number, column: number, target?: number, after = false): Promise<void> {
  return enqueue(async () => {
    const card = find(id);
    if (!card || target === id) return;
    const row = find(target);
    await place(card, column, row ? row.position + (after ? 1 : 0) : (cards()[column]?.length ?? 0));
  });
}

/** B2's keyboard alternative: one row up or down, or to the same row of the next column. */
export function nudge(direction: Direction, id = selected()): Promise<void> {
  return enqueue(async () => {
    const card = find(id);
    if (!card) return;
    const index = columns().findIndex(({ id }) => id === card.columnId);
    const side = direction === "left" ? -1 : direction === "right" ? 1 : 0;
    // The sorted view would not show a step up or down in the core's order.
    if (side === 0 && sorted(card.columnId)) return;
    const column = columns()[index + side];
    if (!column) return;
    const at = direction === "up" ? card.position - 1 : direction === "down" ? card.position + 2 : card.position;
    await place(card, column.id, at);
    reveal.set(card.id);
  });
}

export function moveTo(id: number, column: number): Promise<void> {
  return drop(id, column);
}

export function duplicate(id: number): Promise<void> {
  return enqueue(async () => {
    const card = find(id);
    if (!card) return;
    await Board.duplicateCard(id);
    await read([card.columnId]);
  });
}

export function remove(id: number): Promise<void> {
  return enqueue(async () => {
    const card = find(id);
    if (!card) return;
    if (editing() === id) stopEditing();
    if (selected() === id) selected.set(undefined);
    if (dueEditing() === id) closeDue();
    await Board.deleteCard(id);
    await read([card.columnId]);
  });
}

function step(run: () => Promise<boolean>): Promise<void> {
  return enqueue(async () => {
    if (await run()) await read();
  });
}

export const undo = () => step(() => Board.undo());
export const redo = () => step(() => Board.redo());

export function select(id: number): void {
  if (selected() === id) return;
  void commit();
  react(() => selected.set(id));
}

/** B3 and C1: a field takes the place of the title or of the estimate badge. */
export function edit(id: number | undefined, part: "title" | "estimate" = "title"): void {
  const card = find(id);
  if (!card || (editing() === card.id && field() === part)) return;
  void commit();
  react(() =>
    batch(() => {
      selected.set(card.id);
      field.set(part);
      draft.set(part === "title" ? card.title : String(card.estimate ?? ""));
      editing.set(card.id);
      typing.set(true);
    }),
  );
}

function stopEditing(): void {
  editing.set(undefined);
  typing.set(false);
}

/**
 * Ends the edit with the field's text. An empty title leaves the title; an empty estimate clears it, and anything but 0
 * to 13 leaves it. A field's blur names itself: it may arrive after the other field has opened.
 */
export function commit(part = field()): Promise<void> {
  const id = editing();
  if (id === undefined || part !== field()) return queue;
  const text = draft().trim();
  react(stopEditing);
  return enqueue(async () => {
    const card = find(id);
    if (!card) return;
    if (part === "title") {
      if (!text || text === card.title) return;
      await Board.renameCard(id, text);
    } else {
      const estimate = text === "" ? undefined : Number(text);
      if (estimate !== undefined && !(/^\d+$/.test(text) && estimate <= 13)) return;
      if (estimate === (card.estimate ?? undefined)) return;
      await Board.setCardEstimate(id, estimate);
    }
    await read([card.columnId]);
  });
}

/** Selects a card and brings it into view. */
export function show(id: number): void {
  void commit();
  react(() =>
    batch(() => {
      selected.set(id);
      reveal.set(id);
    }),
  );
}

/** C2: opens the date control on a card, showing its day, else today. */
export function openDue(id: number): void {
  const card = find(id);
  if (!card) return;
  void commit();
  react(() =>
    batch(() => {
      selected.set(id);
      dueDraft.set(card.due ?? dayOf(new Date()));
      dueEditing.set(id);
      typing.set(true);
    }),
  );
}

export function closeDue(): void {
  if (dueEditing() === undefined) return;
  dueEditing.set(undefined);
  typing.set(false);
}

/** Sets or clears a due date. The first date asks for the permission; a refusal leaves the date and the screens as they are. */
export async function setDue(id: number, day: string | undefined): Promise<void> {
  await enqueue(async () => {
    const card = find(id);
    if (!card || (card.due ?? undefined) === day) return;
    await Board.setCardDue(id, day);
    await read([card.columnId]);
  });
  if (day === undefined) return;
  // The system shows its question once; later calls only answer. Outside the queue: the board stays usable meanwhile.
  const asked = await Notifications.permission();
  if (asked !== "default") return;
  await Notifications.requestPermission();
  await enqueue(remind);
}
