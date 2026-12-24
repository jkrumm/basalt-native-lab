import { expect, test } from 'bun:test';

import { NO_SELECTION, selectionReducer, type SelectionAction } from './selection';

const run = (...actions: SelectionAction[]) => actions.reduce(selectionReducer, NO_SELECTION);

test('a tap outside select mode selects nothing', () => {
  expect(run({ type: 'toggle', id: 'a' })).toBe(NO_SELECTION);
});

test('taps toggle in select mode', () => {
  const state = run({ type: 'mode' }, { type: 'toggle', id: 'a' }, { type: 'toggle', id: 'b' }, { type: 'toggle', id: 'a' });
  expect(state.selecting).toBe(true);
  expect([...state.ids]).toEqual(['b']);
});

test('leaving the mode forgets the selection', () => {
  const state = run({ type: 'mode' }, { type: 'toggle', id: 'a' }, { type: 'mode' });
  expect(state).toEqual({ selecting: false, ids: new Set() });
});
