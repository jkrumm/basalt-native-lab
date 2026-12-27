import { expect, test } from 'bun:test';

import type { Card } from '../core';
import { offered, type Context, type Host } from './actions';
import type { Board } from './model';

const card: Card = { id: 1, columnId: 1, position: 0, title: 'one', body: '', label: 'bug', created: 0 };
const board = (editing?: number, byEstimate: number[] = []) =>
  ({
    get: () => ({ columns: [1, 2, 3].map((id) => ({ id, title: `c${id}` })), editing, byEstimate }),
    card: () => card,
  }) as unknown as Board;
const host: Host = { rename: () => {}, pickDue: () => {}, choose: () => {} };
const labels = (context: Context) => offered(context, host).map((item) => item.label);

test("a card's menu and the search sheet offer every action", () => {
  expect(labels({ board: board(), card })).toEqual([
    'Move to c2',
    'Move to c3',
    'Rename',
    'Set estimate',
    'Set due date',
    'Sort by estimate',
    'Duplicate',
    'Delete',
  ]);
});

test("a column's menu offers the sort alone", () => {
  expect(labels({ board: board(), column: 1 })).toEqual(['Sort by estimate']);
  expect(labels({ board: board(undefined, [1]), column: 1 })).toEqual(['Stop sorting by estimate']);
});

test('nothing is offered for the card whose title is being edited, and nothing without a card or column', () => {
  expect(labels({ board: board(1), card })).toEqual([]);
  expect(labels({ board: board(1), column: 1 })).toEqual([]);
  expect(labels({ board: board() })).toEqual([]);
});
