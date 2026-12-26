/** The Due screen's groups: every card with a due date, by date then title. An empty group is left out. */
import { addDays } from '../../lib/day'
import type { BoardCard, Columns } from '../board/-model'

export type DueRow = { card: BoardCard & { due: string }; column: string }
export type DueGroup = { title: 'Overdue' | 'Today' | 'Next 7 days' | 'Later'; rows: DueRow[] }

export function groupDue(columns: Columns, now: string): DueGroup[] {
  const week = addDays(now, 7)
  const rows = columns
    .flatMap((column) =>
      column.cards.flatMap((card) => (card.due ? [{ card: { ...card, due: card.due }, column: column.title }] : [])),
    )
    .toSorted((a, b) => a.card.due.localeCompare(b.card.due) || a.card.title.localeCompare(b.card.title))
  const groups: DueGroup[] = [
    { title: 'Overdue', rows: rows.filter((r) => r.card.due < now) },
    { title: 'Today', rows: rows.filter((r) => r.card.due === now) },
    { title: 'Next 7 days', rows: rows.filter((r) => r.card.due > now && r.card.due <= week) },
    { title: 'Later', rows: rows.filter((r) => r.card.due > week) },
  ]
  return groups.filter((group) => group.rows.length > 0)
}
