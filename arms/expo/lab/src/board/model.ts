// The board over the core: every change is one core operation (B7); undo and redo step through the core's own history (B6).
// The stacks here only remember which columns each step touched, so a step reloads those alone. Pure: tested without the app.
import type { Card, Column, Lab } from '../core';

export type BoardCore = Pick<
  Lab,
  'columns' | 'cards' | 'moveCard' | 'renameCard' | 'duplicateCard' | 'deleteCard' | 'setCardEstimate' | 'undo' | 'redo'
>;

/** How many changes the core's history holds (`HISTORY_DEPTH`). */
export const HISTORY_DEPTH = 100;

export const NOT_SAVED = 'The change was not saved.';
export const NOT_READ = 'The board could not be read back from the core.';
export const NOT_UNDONE = 'The undo could not be applied.';
export const NOT_REDONE = 'The redo could not be applied.';

export interface BoardState {
  columns: Column[];
  cards: Record<number, Card[]>;
  selected?: number;
  editing?: number;
  /** A card the columns are asked to scroll to; they clear it. */
  reveal?: number;
  /** A message for the user, set when a core write failed; the screen shows it once and clears it. */
  notice?: string;
  /** Columns shown sorted by estimate: a view, the core's positions stay. */
  byEstimate: readonly number[];
}

export type Board = NonNullable<ReturnType<typeof createBoard>>;

/** A column by estimate, unestimated last; the sort is stable, so the core's order holds within one value. */
export function byEstimate(cards: readonly Card[]): Card[] {
  const rank = (card: Card) => card.estimate ?? 14;
  return [...cards].sort((a, b) => rank(a) - rank(b));
}

/** Undefined when the core cannot be read at launch: the screen then shows the failure, and the error stays here. */
export function createBoard(core: BoardCore) {
  let columns: Column[];
  let cards: Record<number, Card[]>;
  try {
    columns = core.columns();
    cards = Object.fromEntries(columns.map((c) => [c.id, core.cards(c.id)]));
  } catch (error) {
    console.error(`board: ${String(error)}`);
    return undefined;
  }
  let state: BoardState = { columns, cards, byEstimate: [] };
  // An entry is missing for a change from before this launch: a step over it reads every column again.
  let undone: (number[] | undefined)[] = [];
  let redone: (number[] | undefined)[] = [];
  const listeners = new Set<() => void>();

  const set = (next: Partial<BoardState>) => {
    state = { ...state, ...next };
    listeners.forEach((listener) => listener());
  };
  const reload = (ids: readonly number[] = state.columns.map((c) => c.id)) => {
    const cards = { ...state.cards };
    const read = write(() => {
      for (const id of ids) cards[id] = core.cards(id);
    }, NOT_READ);
    if (read) set({ cards });
  };
  const find = (id: number) => {
    for (const column of state.columns) {
      const card = state.cards[column.id]?.find((c) => c.id === id);
      if (card) return card;
    }
    return undefined;
  };
  /** One core change that adds one history entry: callers rule out the changes the core would not record. */
  /** Returns whether the change was made. */
  const change = (touched: number[], run: () => void): boolean => {
    if (!write(run)) return false;
    undone = [...undone, touched].slice(-HISTORY_DEPTH);
    redone = [];
    reload(touched);
    return true;
  };
  /** A core write that throws leaves the board as it was and says so; the error never leaves this module. */
  const write = (run: () => void, notice = NOT_SAVED): boolean => {
    try {
      run();
      return true;
    } catch (error) {
      console.error(`board: ${String(error)}`);
      set({ notice });
      return false;
    }
  };
  const step = (from: typeof undone, to: typeof undone, run: () => boolean, notice: string) => {
    let moved = false;
    if (!write(() => {
      moved = run();
    }, notice) || !moved)
      return false;
    const touched = from.pop();
    to.push(touched);
    reload(touched);
    set({ editing: undefined });
    return true;
  };

  return {
    get: () => state,
    subscribe: (listener: () => void) => {
      listeners.add(listener);
      return () => void listeners.delete(listener);
    },
    card: find,
    /** `position` counts the target column without the moved card. */
    move(id: number, toColumn: number, position: number) {
      const card = find(id);
      const target = state.cards[toColumn];
      if (!card || !target) return;
      const length = target.length - (card.columnId === toColumn ? 1 : 0);
      const at = Math.max(0, Math.min(position, length));
      if (card.columnId === toColumn && card.position === at) return;
      change([...new Set([card.columnId, toColumn])], () => core.moveCard(id, toColumn, at));
    },
    rename(id: number, text: string) {
      const card = find(id);
      const title = text.trim();
      if (!card || !title || title === card.title) return;
      change([card.columnId], () => core.renameCard(id, title));
    },
    duplicate(id: number) {
      const card = find(id);
      if (card) change([card.columnId], () => core.duplicateCard(id));
    },
    /** A change of estimate (0 to 13); `undefined` clears it. */
    estimate(id: number, value: number | undefined) {
      const card = find(id);
      if (!card || card.estimate === value) return;
      change([card.columnId], () => core.setCardEstimate(id, value));
    },
    sortByEstimate(column: number, on: boolean) {
      const rest = state.byEstimate.filter((id) => id !== column);
      set({ byEstimate: on ? [...rest, column] : rest });
    },
    remove(id: number) {
      const card = find(id);
      if (!card) return;
      const removed = change([card.columnId], () => core.deleteCard(id));
      if (removed && (state.selected === id || state.editing === id)) set({ selected: undefined, editing: undefined });
    },
    undo: () => step(undone, redone, () => core.undo(), NOT_UNDONE),
    redo: () => step(redone, undone, () => core.redo(), NOT_REDONE),
    /** A tap selects; a tap on the selected card edits its title (B3). */
    tap(id: number) {
      if (state.editing === id) return;
      set(state.selected === id ? { editing: id } : { selected: id, editing: undefined });
    },
    /** A double tap edits at once. */
    edit(id: number) {
      set({ selected: id, editing: id });
    },
    /** Ends the edit of `id` with the field's text. */
    commit(id: number, text: string) {
      this.rename(id, text);
      if (state.editing === id) set({ editing: undefined });
    },
    clearNotice() {
      if (state.notice !== undefined) set({ notice: undefined });
    },
    reveal(id: number | undefined) {
      set(id === undefined ? { reveal: undefined } : { reveal: id, selected: id, editing: undefined });
    },
  };
}
