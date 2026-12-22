/**
 * The page's half of undo and redo: it applies nothing itself and draws what the port answers. The port here keeps
 * snapshots as the core keeps its history; the core's own history is tested in `app/src/tests/board.rs`.
 */
import { describe, expect, test } from 'bun:test'
import { createQueryClient } from 'basalt-ui/data'
import { boardQuery } from '../../queries/board'
import { createController } from './-controller'
import { type BoardPort, type Columns, type Op, placeOf, searchCards, sortByEstimate, stepOp } from './-model'
import { boardView } from './-store'

const seed = (): Columns =>
  [1, 2, 3, 4].map((column) => ({
    id: column,
    title: `Column ${column}`,
    cards: Array.from({ length: 20 }, (_, i) => ({ id: column * 100 + i, title: `Review native grid ${column * 100 + i}`, label: 'bug', estimate: null })),
  }))

function memoryPort(): BoardPort {
  let now = seed()
  let next = 1000
  const past: Columns[] = []
  let future: Columns[] = []
  return async (op?: Op) => {
    if (!op) return structuredClone(now)
    if (op.op === 'undo' || op.op === 'redo') {
      const [from, to] = op.op === 'undo' ? [past, future] : [future, past]
      const state = from.pop()
      if (state) {
        to.push(now)
        now = state
      }
      return structuredClone(now)
    }
    past.push(now)
    future = []
    now = structuredClone(now)
    const { column, index, card } = placeOf(now, op.id)!
    if (op.op === 'rename') card.title = op.title
    else if (op.op === 'duplicate') column.cards.splice(index + 1, 0, { ...card, id: next++ })
    else if (op.op === 'setEstimate') card.estimate = op.estimate
    else {
      column.cards.splice(index, 1)
      if (op.op === 'move') now.find((c) => c.id === op.column)!.cards.splice(op.position, 0, card)
    }
    return structuredClone(now)
  }
}

function random(seedValue: number) {
  let state = seedValue
  return (below: number) => {
    state = (state * 48271) % 2147483647
    return state % below
  }
}

function randomOp(columns: Columns, pick: (below: number) => number, step: number): Op {
  const cards = columns.flatMap((c) => c.cards)
  const id = cards[pick(cards.length)]!.id
  const kind = pick(4)
  if (kind === 0) return { op: 'move', id, column: 1 + pick(4), position: pick(10) }
  if (kind === 1) return { op: 'rename', id, title: `renamed ${step}` }
  return kind === 2 ? { op: 'duplicate', id } : { op: 'delete', id }
}

describe('board controller', () => {
  test('undo and redo of 50 random operations return the exact states', async () => {
    const client = createQueryClient()
    const port = memoryPort()
    client.setQueryData(boardQuery.queryKey, await port())
    const controller = createController(client, port)
    const start = controller.columns()
    const pick = random(7)
    for (let step = 0; step < 50; step++) await controller.run(randomOp(controller.columns(), pick, step))
    const end = controller.columns()
    expect(end).not.toEqual(start)
    for (let step = 0; step < 50; step++) await controller.undo()
    expect(controller.columns()).toEqual(start)
    for (let step = 0; step < 50; step++) await controller.redo()
    expect(controller.columns()).toEqual(end)
  })
})

describe('board steps', () => {
  test('two steps asked before the first answers move the card two places', async () => {
    const client = createQueryClient()
    const port = memoryPort()
    client.setQueryData(boardQuery.queryKey, await port())
    const controller = createController(client, port)
    boardView.select(105)
    await Promise.all([controller.moveUp(), controller.moveUp()])
    expect(placeOf(controller.columns(), 105)?.index).toBe(3)
  })
})

describe('board selection', () => {
  test('a delete of the selected card, and an undo that takes its duplicate back, leave no card selected', async () => {
    const client = createQueryClient()
    const port = memoryPort()
    client.setQueryData(boardQuery.queryKey, await port())
    const controller = createController(client, port)
    boardView.select(105)
    await controller.deleteCard(105)
    expect(boardView.get().selected).toBeNull()
    await controller.run({ op: 'duplicate', id: 110 })
    boardView.select(1000)
    await controller.undo()
    expect(boardView.get().selected).toBeNull()
  })
})

describe('board model', () => {
  test('sorting by estimate puts the smallest first and none last, keeping the order of equals', () => {
    const columns: Columns = [
      { id: 1, title: 'A', cards: [
        { id: 1, title: 'a', label: 'bug', estimate: 5 },
        { id: 2, title: 'b', label: 'bug', estimate: null },
        { id: 3, title: 'c', label: 'bug', estimate: 0 },
        { id: 4, title: 'd', label: 'bug', estimate: 5 },
      ] },
    ]
    expect(sortByEstimate(columns)[0]?.cards.map((card) => card.id)).toEqual([3, 1, 4, 2])
  })

  test('a step stops at the ends of the column', () => {
    expect(stepOp(seed(), 100, -1)).toBeUndefined()
    expect(stepOp(seed(), 119, 1)).toBeUndefined()
    expect(stepOp(seed(), 101, -1)).toEqual({ op: 'move', id: 101, column: 1, position: 0 })
  })

  test('the search ranks a substring over loose letters and ignores an empty query', () => {
    expect(searchCards(seed(), '')).toEqual([])
    expect(searchCards(seed(), 'grid 305')[0]?.card.id).toBe(305)
    expect(searchCards(seed(), 'rvw ntv', 3)).toHaveLength(3)
    expect(searchCards(seed(), 'zzz')).toEqual([])
  })
})
