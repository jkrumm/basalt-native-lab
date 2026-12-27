// Due dates as calendar days (`YYYY-MM-DD`, local), compared as strings; a day is never read as an instant. Pure.
export interface Dated {
  id: number;
  title: string;
  due?: string;
}

const MONTHS = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
/** The hour of a due day its notification fires at. */
export const REMIND_HOUR = 9;
/** What iOS keeps pending for one app. */
export const REMIND_LIMIT = 64;

const two = (n: number) => String(n).padStart(2, '0');

export const dayOf = (date: Date) => `${date.getFullYear()}-${two(date.getMonth() + 1)}-${two(date.getDate())}`;

export const partsOf = (day: string) => {
  const [year, month, date] = day.split('-').map(Number) as [number, number, number];
  return { year, month, day: date };
};

/** Local midnight of the day, for the date control. */
export const dateOf = (day: string) => {
  const { year, month, day: date } = partsOf(day);
  return new Date(year, month - 1, date);
};

export const addDays = (day: string, days: number) => {
  const date = dateOf(day);
  date.setDate(date.getDate() + days);
  return dayOf(date);
};

/** The badge: day and short month. */
export const dueLabel = (day: string) => `${partsOf(day).day} ${MONTHS[partsOf(day).month - 1]}`;

export const GROUPS = ['Overdue', 'Today', 'Next 7 days', 'Later'] as const;
export type Group = (typeof GROUPS)[number];

export function groupOf(due: string, today: string): Group {
  if (due < today) return 'Overdue';
  if (due === today) return 'Today';
  return due <= addDays(today, 7) ? 'Next 7 days' : 'Later';
}

const dated = <T extends Dated>(cards: readonly T[]) => cards.filter((c): c is T & { due: string } => !!c.due);

const inOrder = <T extends Dated & { due: string }>(a: T, b: T) =>
  a.due.localeCompare(b.due) || a.title.localeCompare(b.title) || a.id - b.id;

/** The Due screen: every dated card, by date then title; an empty group is left out. */
export function dueGroups<T extends Dated>(cards: readonly T[], today: string): { title: Group; cards: T[] }[] {
  const sorted = dated(cards).sort(inOrder);
  return GROUPS.map((title) => ({ title, cards: sorted.filter((c) => groupOf(c.due, today) === title) })).filter(
    (group) => group.cards.length > 0,
  );
}

export interface Reminder {
  id: string;
  due: string;
  title: string;
}

/** The notifications that should be pending: one for each card whose 09:00 is still ahead, the earliest first. */
export function reminders(cards: readonly Dated[], now: Date): Reminder[] {
  const today = dayOf(now);
  const todayAhead = now.getHours() < REMIND_HOUR;
  return dated(cards)
    .filter((c) => c.due > today || (c.due === today && todayAhead))
    .sort(inOrder)
    .slice(0, REMIND_LIMIT)
    .map((c) => ({ id: `due-${c.id}-${c.due}`, due: c.due, title: c.title }));
}

/** What turns the system's pending list into the wanted one. */
export function reminderChanges(pending: readonly { id: string; title: string }[], wanted: readonly Reminder[]) {
  const have = new Map(pending.map((p) => [p.id, p.title]));
  const keep = new Set(wanted.map((w) => w.id));
  return {
    cancel: pending.filter((p) => !keep.has(p.id)).map((p) => p.id),
    add: wanted.filter((w) => have.get(w.id) !== w.title),
  };
}
