import { expect, test } from 'bun:test';

import { columnsFor, matches } from './layout';

test('the column count follows the width', () => {
  expect(columnsFor(390)).toBe(4);
  expect(columnsFor(430)).toBe(4);
  expect(columnsFor(1024)).toBe(10);
  expect(columnsFor(40)).toBe(1);
});

test('the search looks at title and author', () => {
  const photo = { title: 'Harbour', author: 'Ada' };
  expect(matches(photo, 'harb')).toBe(true);
  expect(matches(photo, 'ADA')).toBe(true);
  expect(matches(photo, '')).toBe(true);
  expect(matches(photo, 'boat')).toBe(false);
});
