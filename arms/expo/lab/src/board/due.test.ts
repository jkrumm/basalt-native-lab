import { expect, test } from 'bun:test';

import { addDays, dueGroups, dueLabel, reminderChanges, reminders } from './due';

const today = '2026-12-27';
const card = (id: number, days: number | undefined, title = `card ${id}`) => ({
  id,
  title,
  due: days === undefined ? undefined : addDays(today, days),
});
const listed = (cards: ReturnType<typeof card>[]) =>
  dueGroups(cards, today).map((g) => [g.title, g.cards.map((c) => c.id)]);

test('the groups meet at yesterday, today, today+1, +7 and +8, across a year end', () => {
  expect(listed([card(5, 8), card(4, 7), card(3, 1), card(2, 0), card(1, -1), card(6, undefined)])).toEqual([
    ['Overdue', [1]],
    ['Today', [2]],
    ['Next 7 days', [3, 4]],
    ['Later', [5]],
  ]);
  expect(addDays(today, 7)).toBe('2027-01-03');
});

test('a group is ordered by date, then title; an empty one is left out', () => {
  expect(listed([card(1, 3, 'b'), card(2, 3, 'a'), card(3, 2, 'z')])).toEqual([['Next 7 days', [3, 2, 1]]]);
  expect(listed([card(1, undefined)])).toEqual([]);
});

test('the badge is day and short month', () => {
  expect(dueLabel('2027-01-05')).toBe('5 Jan');
});

test('a notification is pending for each card whose 09:00 is ahead', () => {
  const cards = [card(1, -1), card(2, 0), card(3, 1), card(4, undefined)];
  const ids = (hour: number, minute = 0) => reminders(cards, new Date(2026, 11, 27, hour, minute)).map((r) => r.id);
  expect(ids(8, 59)).toEqual(['due-2-2026-12-27', 'due-3-2026-12-28']);
  expect(ids(9)).toEqual(['due-3-2026-12-28']);
});

test('over the system limit the earliest days stay', () => {
  const cards = Array.from({ length: 80 }, (_, i) => card(i + 1, 80 - i));
  const wanted = reminders(cards, new Date(2026, 11, 27, 8));
  expect(wanted.length).toBe(64);
  expect(wanted[0]!.due).toBe(addDays(today, 1));
  expect(wanted.at(-1)!.due).toBe(addDays(today, 64));
});

test('the pending list is brought in line: a changed date or title is replaced, the rest goes', () => {
  const wanted = reminders([card(1, 1, 'renamed'), card(2, 2)], new Date(2026, 11, 27, 8));
  const changes = reminderChanges(
    [
      { id: 'due-1-2026-12-28', title: 'card 1' },
      { id: 'due-2-2026-12-29', title: 'card 2' },
      { id: 'due-3-2026-12-30', title: 'card 3' },
    ],
    wanted,
  );
  expect(changes.cancel).toEqual(['due-3-2026-12-30']);
  expect(changes.add.map((r) => r.id)).toEqual(['due-1-2026-12-28']);
});
