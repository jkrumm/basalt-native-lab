/**
 * The board as the page reads it: the core's columns and the changes it can ask for. The core owns the data and the
 * history; every change answers with the whole board (`lab_board`).
 */
import type { CardPlace } from '../../lab/actions'

export type BoardCard = { id: number; title: string; label: string; estimate: number | null; due?: string | null }
export type BoardColumn = { id: number; title: string; cards: BoardCard[] }
export type Columns = BoardColumn[]

export type Op =
  | { op: 'move'; id: number; column: number; position: number }
  | { op: 'rename'; id: number; title: string }
  | { op: 'setEstimate'; id: number; estimate: number | null }
  | { op: 'setDue'; id: number; due: string | null }
  | { op: 'duplicate'; id: number }
  | { op: 'delete'; id: number }
  | { op: 'undo' }
  | { op: 'redo' }

/** Runs `op` (none reads only) and answers with the board after it. */
export type BoardPort = (op?: Op) => Promise<Columns>

export type Place = { column: BoardColumn; index: number; card: BoardCard }

export function placeOf(columns: Columns, id: number): Place | undefined {
  for (const column of columns) {
    const index = column.cards.findIndex((card) => card.id === id)
    if (index >= 0) return { column, index, card: column.cards[index]! }
  }
  return undefined
}

/** The card's place as `allowed` reads it. */
export function cardPlace(columns: Columns, id: number): CardPlace | null {
  const place = placeOf(columns, id)
  if (!place) return null
  return { index: place.index, count: place.column.cards.length, column: columns.indexOf(place.column), columns: columns.length }
}

/** The move one step up (-1) or down (1) in the card's column; none past an end. */
export function stepOp(columns: Columns, id: number, step: -1 | 1): Op | undefined {
  const place = placeOf(columns, id)
  if (!place) return undefined
  const position = place.index + step
  if (position < 0 || position >= place.column.cards.length) return undefined
  return { op: 'move', id, column: place.column.id, position }
}

/** The move into the column to the left (-1) or right (1), at the card's height or the column's end. */
export function columnOp(columns: Columns, id: number, step: -1 | 1): Op | undefined {
  const place = placeOf(columns, id)
  if (!place) return undefined
  const to = columns[columns.indexOf(place.column) + step]
  if (!to) return undefined
  return { op: 'move', id, column: to.id, position: Math.min(place.index, to.cards.length) }
}

/** The columns with each one's cards by estimate, smallest first and none last; the order inside a column is kept. */
export function sortByEstimate(columns: Columns): Columns {
  const rank = (estimate: number | null) => (estimate === null ? Number.POSITIVE_INFINITY : estimate)
  return columns.map((column) => ({
    ...column,
    cards: column.cards.toSorted((a, b) => rank(a.estimate) - rank(b.estimate)),
  }))
}

/** 3: the title holds the query; 2: every word of it; 1: its letters in order; 0: no match. */
function score(title: string, query: string): number {
  if (title.includes(query)) return 3
  if (query.split(/\s+/).every((word) => title.includes(word))) return 2
  let at = 0
  for (const letter of query.replace(/\s+/g, '')) {
    at = title.indexOf(letter, at) + 1
    if (at === 0) return 0
  }
  return 1
}

/** The best `limit` cards for a typed query, fuzzy over every title; none for an empty one. */
export function searchCards(columns: Columns, query: string, limit = 20): Place[] {
  const needle = query.trim().toLowerCase()
  if (needle === '') return []
  return columns
    .flatMap((column) =>
      column.cards.map((card, index) => ({ place: { column, index, card }, score: score(card.title.toLowerCase(), needle) })),
    )
    .filter((hit) => hit.score > 0)
    .toSorted((a, b) => b.score - a.score)
    .slice(0, limit)
    .map((hit) => hit.place)
}
