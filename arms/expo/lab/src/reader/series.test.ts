import { expect, test } from 'bun:test';
import { readFileSync } from 'node:fs';

import { parseSeries } from './series';

test('the series parser returns the 365 days', () => {
  const csv = readFileSync(new URL('../../../../../dataset/reader/series.csv', import.meta.url), 'utf8');
  const rows = csv.trim().split('\n').slice(1).map((line) => {
    const [date, value] = line.split(',');
    return { date: date!, value: Number(value) };
  });
  const days = parseSeries(rows);
  expect(days).toHaveLength(365);
  expect(days.at(-1)!.day - days[0]!.day).toBe(364 * 86_400_000);
  expect(() => parseSeries([{ date: 'x', value: 1 }])).toThrow('bad date');
});
