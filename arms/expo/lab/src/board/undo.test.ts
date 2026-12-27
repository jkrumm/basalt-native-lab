import { expect, test } from 'bun:test';

import type { Card } from '../core';
import { dropPosition, lineRow } from './geometry';
import { byEstimate, createBoard, NOT_READ, NOT_SAVED, NOT_UNDONE, type BoardCore } from './model';

/** The core's semantics in memory: dense positions, one history entry for each change that changes something. */
function fakeCore() {
  let cards: Card[] = [];
  let next = 1;
  for (let column = 1; column <= 4; column++)
    for (let position = 0; position < 20; position++, next++)
      cards.push({ id: next, columnId: column, position, title: `card ${next}`, body: '', label: 'bug', created: 0 });
  const past: Card[][] = [];
  let future: Card[][] = [];
  const column = (id: number) => cards.filter((c) => c.columnId === id).sort((a, b) => a.position - b.position);
  const edit = (run: (lists: Map<number, Card[]>) => void) => {
    const lists = new Map([1, 2, 3, 4].map((id) => [id, column(id).map((c) => ({ ...c }))]));
    run(lists);
    const after = [...lists].flatMap(([id, list]) => list.map((c, position) => ({ ...c, columnId: id, position })));
    const key = (all: Card[]) => JSON.stringify([...all].sort((a, b) => a.id - b.id));
    if (key(after) === key(cards)) return;
    past.push(cards);
    future = [];
    cards = after;
  };
  const locate = (lists: Map<number, Card[]>, id: number) => {
    for (const list of lists.values()) {
      const index = list.findIndex((c) => c.id === id);
      if (index >= 0) return { list, index };
    }
    throw new Error(`no card ${id}`);
  };
  const core: BoardCore = {
    columns: () => [1, 2, 3, 4].map((id) => ({ id, position: id - 1, title: `${id}` })),
    cards: (id) => column(id).map((c) => ({ ...c })),
    moveCard: (id, to, at) =>
      edit((lists) => {
        const { list, index } = locate(lists, id);
        const [card] = list.splice(index, 1);
        const target = lists.get(to)!;
        target.splice(Math.min(at, target.length), 0, card!);
      }),
    renameCard: (id, title) =>
      edit((lists) => {
        const { list, index } = locate(lists, id);
        list[index]!.title = title;
      }),
    duplicateCard: (id) => {
      const copy = next++;
      edit((lists) => {
        const { list, index } = locate(lists, id);
        list.splice(index + 1, 0, { ...list[index]!, id: copy });
      });
      return copy;
    },
    deleteCard: (id) =>
      edit((lists) => {
        const { list, index } = locate(lists, id);
        list.splice(index, 1);
      }),
    setCardEstimate: (id, estimate) =>
      edit((lists) => {
        const { list, index } = locate(lists, id);
        list[index]!.estimate = estimate;
      }),
    undo: () => {
      const before = past.pop();
      if (!before) return false;
      future.push(cards);
      cards = before;
      return true;
    },
    redo: () => {
      const after = future.pop();
      if (!after) return false;
      past.push(cards);
      cards = after;
      return true;
    },
  };
  return core;
}

const snapshot = (core: BoardCore) => [1, 2, 3, 4].map((id) => core.cards(id));
const shown = (cards: Record<number, Card[]>) => [1, 2, 3, 4].map((id) => cards[id]);

test('undo and redo of 50 random operations return the exact start state', () => {
  let seed = 7;
  const random = (n: number) => {
    seed = (seed * 48271) % 2147483647;
    return seed % n;
  };
  const core = fakeCore();
  const board = createBoard(core);
  const start = snapshot(core);
  let changes = 0;
  while (changes < 50) {
    const all = Object.values(board.get().cards).flat();
    const card = all[random(all.length)]!;
    const before = JSON.stringify(snapshot(core));
    const op = random(4);
    if (op === 0) board.move(card.id, 1 + random(4), random(25));
    else if (op === 1) board.rename(card.id, `title ${random(3)}`);
    else if (op === 2) board.duplicate(card.id);
    else board.remove(card.id);
    if (JSON.stringify(snapshot(core)) !== before) changes += 1;
    expect(shown(board.get().cards)).toEqual(snapshot(core));
  }
  const end = snapshot(core);

  let steps = 0;
  while (board.undo()) {
    steps += 1;
    expect(shown(board.get().cards)).toEqual(snapshot(core));
  }
  expect(steps).toBe(50);
  expect(shown(board.get().cards)).toEqual(start);
  while (board.redo());
  expect(shown(board.get().cards)).toEqual(end);
});

test('a change the core would not record leaves no step, so undo reverts the change before it', () => {
  const core = fakeCore();
  const board = createBoard(core);
  const [first, second] = board.get().cards[1]!;
  board.rename(first!.id, 'changed');
  board.move(second!.id, 1, 1);
  board.rename(second!.id, `  ${second!.title} `);
  board.rename(second!.id, '');
  board.undo();
  expect(board.get().cards[1]![0]!.title).toBe(first!.title);
  expect(board.undo()).toBe(false);
});

test('a board opened on an earlier history reloads every column on undo', () => {
  const core = fakeCore();
  const start = snapshot(core);
  core.moveCard(1, 3, 0);
  const board = createBoard(core);
  expect(board.undo()).toBe(true);
  expect(shown(board.get().cards)).toEqual(start);
});

test('redo after an undo of an earlier launch reloads the columns that change touched', () => {
  const core = fakeCore();
  core.moveCard(41, 3, 5);
  const board = createBoard(core);
  board.rename(1, 'renamed');
  const end = snapshot(core);
  while (board.undo());
  while (board.redo()) expect(shown(board.get().cards)).toEqual(snapshot(core));
  expect(shown(board.get().cards)).toEqual(end);
});

test('a drop takes the place of the card shown there, or the end', () => {
  const list = [10, 11, 12, 13].map((id, position) => ({
    id, columnId: 1, position, title: '', body: '', label: 'bug', created: 0,
  }));
  expect(dropPosition(list, list, 10, 2)).toBe(2);
  expect(dropPosition(list, list, 99, 0)).toBe(0);
  expect(dropPosition(list, list, 99, 9)).toBe(4);
  expect(dropPosition(list, list, 10, -1)).toBe(0);
  // The search field shows 11 and 13: the second shown row is 13's place.
  const filtered = [list[1]!, list[3]!];
  expect(dropPosition(list, filtered, 99, 1)).toBe(3);
  expect(dropPosition(list, filtered, 99, 5)).toBe(4);
  // Down its own column the card lands below the one under the finger, up or from elsewhere above it.
  expect(lineRow(list, list, 10, 2)).toBe(3);
  expect(lineRow(list, list, 13, 1)).toBe(1);
  expect(lineRow(list, list, 99, 2)).toBe(2);
  expect(lineRow(list, list, 10, 9)).toBe(4);
  // 12 is hidden: letting 13 go below 10 puts it above its own row.
  expect(lineRow(list, [list[0]!, list[3]!], 13, 1)).toBe(1);
});

test('an estimate is one undoable change, and the sort orders a column by it without moving the core cards', () => {
  const core = fakeCore();
  const board = createBoard(core);
  const [first, second] = board.get().cards[1]!;
  board.estimate(second!.id, 8);
  board.estimate(first!.id, 2);
  board.sortByEstimate(1, true);
  expect(board.get().byEstimate).toEqual([1]);
  expect(byEstimate(board.get().cards[1]!).slice(0, 2).map((c) => c.id)).toEqual([first!.id, second!.id]);
  expect(board.get().cards[1]!.map((c) => c.id)).toEqual(core.cards(1).map((c) => c.id));
  expect(board.undo()).toBe(true);
  expect(board.get().cards[1]![0]!.estimate).toBeUndefined();
  board.sortByEstimate(1, false);
  expect(board.get().byEstimate).toEqual([]);
});

test('a core write that throws leaves the board as it was, with a notice and no uncaught error', () => {
  const core = fakeCore();
  const failing: BoardCore = {
    ...core,
    renameCard: () => {
      throw new Error('database or disk is full');
    },
  };
  const board = createBoard(failing);
  const start = snapshot(failing);
  const [first] = board.get().cards[1]!;
  expect(() => board.rename(first!.id, 'changed')).not.toThrow();
  expect(board.get().notice).toBe(NOT_SAVED);
  expect(shown(board.get().cards)).toEqual(start);
  expect(board.undo()).toBe(false);
  board.clearNotice();
  expect(board.get().notice).toBeUndefined();
});

test('a read-back the core fails on leaves a notice and no uncaught error', () => {
  let broken = false;
  const core = fakeCore();
  const flaky: BoardCore = {
    ...core,
    cards: (id) => {
      if (broken) throw new Error('database is locked');
      return core.cards(id);
    },
  };
  const board = createBoard(flaky);
  const [first] = board.get().cards[1]!;
  broken = true;
  expect(() => board.rename(first!.id, 'changed')).not.toThrow();
  expect(board.get().notice).toBe(NOT_READ);
});

test('a delete the core fails on keeps the card selected', () => {
  const core = fakeCore();
  const failing: BoardCore = {
    ...core,
    deleteCard: () => {
      throw new Error('database or disk is full');
    },
  };
  const board = createBoard(failing);
  const [first] = board.get().cards[1]!;
  board.tap(first!.id);
  board.remove(first!.id);
  expect(board.get().selected).toBe(first!.id);
  expect(board.get().notice).toBe(NOT_SAVED);
});

test('an undo the core fails on keeps its history for the next undo', () => {
  let broken = false;
  const core = fakeCore();
  const flaky: BoardCore = {
    ...core,
    undo: () => {
      if (broken) throw new Error('database is locked');
      return core.undo();
    },
  };
  const board = createBoard(flaky);
  const [first] = board.get().cards[1]!;
  board.rename(first!.id, 'changed');
  broken = true;
  expect(() => board.undo()).not.toThrow();
  expect(board.get().notice).toBe(NOT_UNDONE);
  broken = false;
  expect(board.undo()).toBe(true);
  expect(board.get().cards[1]![0]!.title).toBe(first!.title);
});
