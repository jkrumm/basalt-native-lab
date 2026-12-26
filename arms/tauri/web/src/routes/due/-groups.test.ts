import { expect, test } from 'bun:test'
import type { Columns } from '../board/-model'
import { groupDue } from './-groups'

const card = (id: number, title: string, due: string | null) => ({ id, title, label: 'lab', estimate: null, due })

const columns: Columns = [
  { id: 1, title: 'Backlog', cards: [card(1, 'yesterday', '2028-02-28'), card(2, 'today', '2028-02-29'), card(3, 'tomorrow', '2028-03-01')] },
  { id: 2, title: 'Done', cards: [card(4, 'a week ahead', '2028-03-07'), card(5, 'eight days', '2028-03-08'), card(6, 'undated', null), card(7, 'b', '2028-03-01'), card(8, 'a', '2028-03-01')] },
]

test('the boundaries: yesterday is overdue, today its own, +1 to +7 the week, +8 later', () => {
  const groups = groupDue(columns, '2028-02-29').map((g) => [g.title, g.rows.map((r) => r.card.id)])
  expect(groups).toEqual([
    ['Overdue', [1]],
    ['Today', [2]],
    ['Next 7 days', [8, 7, 3, 4]],
    ['Later', [5]],
  ])
})

test('an empty group is left out, and no dated card gives none', () => {
  expect(groupDue(columns, '2029-01-01').map((g) => g.title)).toEqual(['Overdue'])
  expect(groupDue([{ id: 1, title: 'Backlog', cards: [card(1, 'x', null)] }], '2028-01-01')).toEqual([])
})
