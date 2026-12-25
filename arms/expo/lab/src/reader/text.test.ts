import { expect, test } from 'bun:test';
import { readdirSync, readFileSync } from 'node:fs';

import { cutFences, findMatches, headings, plainText } from './text';

const dir = new URL('../../../../../dataset/reader/chapters/', import.meta.url);
const corpus = readdirSync(dir).sort().map((name) => cutFences(readFileSync(new URL(name, dir), 'utf8')));
const texts = corpus.map(plainText);

test('find returns the chapter of a phrase, across a source line break and markup', () => {
  // ch01-02 is the fourth file.
  expect(findMatches(texts, 'Anatomy of a Rust Program').map((m) => m.chapter)).toEqual([3]);
  expect(findMatches(['one', plainText('A `Vec` of\n[the items](x.html) and more')], 'vec of the items and')[0]!.chapter).toBe(1);
  expect(findMatches(texts, '')).toEqual([]);
});

test('contents lists level 2 headings with their place in the chapter', () => {
  const found = headings(['# One\n\ntext\n\n```sh\n# a comment\n```\n\n## The `two`\n\nmore\n\n### three']);
  expect(found.map(({ level, title }) => [level, title])).toEqual([[1, 'One'], [2, 'The two']]);
  expect(found[1]!.at).toBeGreaterThan(found[0]!.at);
  const book = headings(corpus);
  // A section file opens with a level 2 heading, a chapter file with level 1: every file is listed.
  expect(new Set(book.map((h) => h.chapter)).size).toBe(corpus.length);
  expect(book.filter((h) => h.level === 2).length).toBeGreaterThan(corpus.length);
  expect(book.every((h) => h.at >= 0 && h.at < 1)).toBe(true);
});

test('fence attributes are cut to the language, in quotes too', () => {
  expect(cutFences('> ```rust,ignore\nx\n```')).toBe('> ```rust\nx\n```');
});
