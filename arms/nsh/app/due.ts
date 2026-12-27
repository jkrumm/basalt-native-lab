// C2: which group of the Due screen a card is in, and which notifications should be pending. A day is the core's
// `YYYY-MM-DD`, read in local time, so days compare as strings.

export const GROUPS = ["Overdue", "Today", "Next 7 days", "Later"] as const;
export type Group = (typeof GROUPS)[number];

/** The most notifications the system keeps pending (iOS). */
export const PENDING_LIMIT = 64;

const MONTHS = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];

const two = (value: number) => String(value).padStart(2, "0");
export const dayOf = (date: Date) => `${date.getFullYear()}-${two(date.getMonth() + 1)}-${two(date.getDate())}`;

function at(day: string, hour: number, plus = 0): Date {
  const [year, month, date] = day.split("-").map(Number);
  return new Date(year, month - 1, date + plus, hour);
}

export const plusDays = (day: string, days: number) => dayOf(at(day, 12, days));

/** Day and short month, as the badge shows a date. */
export function badge(day: string): string {
  const [, month, date] = day.split("-").map(Number);
  return `${date} ${MONTHS[month - 1]}`;
}

export function groupOf(due: string, today: string): Group {
  if (due < today) return "Overdue";
  if (due === today) return "Today";
  return due <= plusDays(today, 7) ? "Next 7 days" : "Later";
}

interface Dated {
  id: number;
  title: string;
  due?: string | null;
}

/** The dated cards under their groups, by date and then title; an empty group is left out. */
export function groups<T extends Dated>(cards: readonly T[], today: string): { title: Group; cards: T[] }[] {
  const dated = cards.filter((card): card is T & { due: string } => !!card.due);
  dated.sort((a, b) => a.due.localeCompare(b.due) || a.title.localeCompare(b.title));
  return GROUPS.map((title) => ({ title, cards: dated.filter(({ due }) => groupOf(due, today) === title) })).filter(
    (group) => group.cards.length > 0,
  );
}

/** A card's notification is pending while 09:00 of its day is ahead; the earliest ones where the system's limit is met. */
export function reminders(cards: readonly Dated[], now: Date): { id: number; title: string; day: string }[] {
  return cards
    .flatMap(({ id, title, due }) => (due && at(due, 9) > now ? [{ id, title, day: due }] : []))
    .sort((a, b) => a.day.localeCompare(b.day) || a.id - b.id)
    .slice(0, PENDING_LIMIT);
}
