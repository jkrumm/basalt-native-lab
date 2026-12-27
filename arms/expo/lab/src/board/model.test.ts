import { expect, test } from 'bun:test';

import { createBoard, type BoardCore } from './model';

const core = (over: Partial<BoardCore>): BoardCore => ({
  columns: () => [{ id: 1 }],
  cards: () => [],
  moveCard: () => {},
  renameCard: () => {},
  duplicateCard: () => 0,
  deleteCard: () => {},
  setCardEstimate: () => {},
  undo: () => false,
  redo: () => false,
  ...over,
});

test('a core whose columns cannot be read at launch gives no board, and nothing is thrown', () => {
  const failing = core({
    columns: () => {
      throw new Error('the database is locked');
    },
  });
  expect(createBoard(failing)).toBeUndefined();
});

test('a core whose cards cannot be read at launch gives no board, and nothing is thrown', () => {
  const failing = core({
    cards: () => {
      throw new Error('the database is locked');
    },
  });
  expect(createBoard(failing)).toBeUndefined();
});

test('a readable core gives a board with its columns and cards', () => {
  const board = createBoard(core({ cards: () => [] }));
  expect(board?.get().columns).toEqual([{ id: 1 }]);
  expect(board?.get().cards).toEqual({ 1: [] });
});
