import { expect, test } from 'bun:test';

import { boardDrawn } from './ready';

const columns = [{ id: 1 }, { id: 2 }, { id: 3 }];
const cards = { 1: ['a'], 2: ['b'], 3: ['c'] };

test('board ready waits for layout', () => {
  expect(boardDrawn(columns, cards, new Set())).toBe(false);
  expect(boardDrawn(columns, cards, new Set([1]))).toBe(false);
  // The third column is off screen at launch.
  expect(boardDrawn(columns, cards, new Set([1, 2]))).toBe(true);
});

test('a column without cards has nothing to lay out', () => {
  expect(boardDrawn(columns, { 1: ['a'] }, new Set([1]))).toBe(true);
});
