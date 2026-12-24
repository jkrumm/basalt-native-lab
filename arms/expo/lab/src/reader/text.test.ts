import { expect, test } from 'bun:test';
import { readdirSync, readFileSync } from 'node:fs';

import { cutFences, findMatches, plainText } from './text';

const dir = new URL('../../../../../dataset/reader/chapters/', import.meta.url);
const texts = readdirSync(dir).sort().map((name) => plainText(cutFences(readFileSync(new URL(name, dir), 'utf8'))));

test('find returns the chapter of a phrase, across a source line break and markup', () => {
  // ch01-02 is the fourth file.
  expect(findMatches(texts, 'Anatomy of a Rust Program').map((m) => m.chapter)).toEqual([3]);
  expect(findMatches(['one', plainText('A `Vec` of\n[the items](x.html) and more')], 'vec of the items and')[0]!.chapter).toBe(1);
  expect(findMatches(texts, '')).toEqual([]);
});

test('fence attributes are cut to the language, in quotes too', () => {
  expect(cutFences('> ```rust,ignore\nx\n```')).toBe('> ```rust\nx\n```');
});
