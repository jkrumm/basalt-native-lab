import { expect, test } from 'bun:test';

import { searchCards } from './search';

const cards = ['fix slow grid', 'review native grid', 'review stale decoder', 'ship small cache'].map((title) => ({ title }));
const titles = (query: string, limit = 20) => searchCards(query, cards, limit).map((c) => c.title);

test('a card with more of the words comes first, and one word is enough to be listed', () => {
  expect(titles('review native grid')[0]).toBe('review native grid');
  expect(titles('review native grid')).toContain('fix slow grid');
  expect(titles('review native grid')).not.toContain('ship small cache');
});

test('no query lists the first cards; no match lists none', () => {
  expect(titles('', 2)).toEqual(['fix slow grid', 'review native grid']);
  expect(titles('zzz')).toEqual([]);
});
