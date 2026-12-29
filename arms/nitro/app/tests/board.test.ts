import { expect, test } from 'bun:test'
import { createBoard, type BoardCore } from '../src/board/model'
import { searchCards } from '../src/board/search'

/** The core's board rules as far as the model leans on them: stable ids, dense positions, one history entry a change. */
function fakeCore() {
  interface State {
    columns: Record<number, number[]>
    titles: Record<number, string>
  }
  let state: State = { columns: { 1: [1, 2, 3], 2: [4] }, titles: { 1: 'a', 2: 'b', 3: 'c', 4: 'd' } }
  const past: State[] = []
  const future: State[] = []
  const change = (run: (next: State) => void) => {
    past.push(state)
    future.length = 0
    state = structuredClone(state)
    run(state)
  }
  const take = (next: State, id: number) => {
    for (const list of Object.values(next.columns)) if (list.includes(id)) list.splice(list.indexOf(id), 1)
  }
  const step = (from: State[], to: State[]) => {
    const found = from.pop()
    if (!found) return false
    to.push(state)
    state = found
    return true
  }
  const core: BoardCore = {
    columns: () => [1, 2].map((id) => ({ id, title: `column ${id}` })),
    cards: (column) =>
      state.columns[column]!.map((id, position) => ({ id, columnId: column, position, title: state.titles[id]!, body: '', label: 'bug' })),
    moveCard: (id, to, position) =>
      change((next) => {
        take(next, id)
        next.columns[to]!.splice(position, 0, id)
      }),
    renameCard: (id, title) => change((next) => void (next.titles[id] = title)),
    duplicateCard: (id) =>
      change((next) => {
        next.titles[9] = 'copy'
        for (const list of Object.values(next.columns)) if (list.includes(id)) list.splice(list.indexOf(id) + 1, 0, 9)
      }),
    deleteCard: (id) => change((next) => take(next, id)),
    undo: () => step(past, future),
    redo: () => step(future, past),
  }
  return core
}

const titles = (board: ReturnType<typeof createBoard>, column: number) => board.get().cards[column]!.map((c) => c.title)

test('a move within and between columns persists in the core', () => {
  const core = fakeCore()
  const board = createBoard(core)
  board.dropOnCard(1, 3)
  expect(titles(board, 1)).toEqual(['b', 'c', 'a'])
  board.moveToEnd(2, 2)
  expect(titles(createBoard(core), 2)).toEqual(['d', 'b'])
})

test('an edit persists, trimmed, and an empty one changes nothing', () => {
  const core = fakeCore()
  const board = createBoard(core)
  board.tap(1)
  board.tap(1)
  expect(board.get().editing).toBe(1)
  board.commit(1, '  renamed ')
  board.commit(2, '   ')
  expect(board.get().editing).toBeUndefined()
  expect(titles(createBoard(core), 1)).toEqual(['renamed', 'b', 'c'])
})

test('undo and redo step through the core history, one step a change', () => {
  const board = createBoard(fakeCore())
  board.remove(2)
  board.duplicate(1)
  board.move(3, 1, 0)
  board.undo()
  board.undo()
  expect(titles(board, 1)).toEqual(['a', 'c'])
  board.redo()
  expect(titles(board, 1)).toEqual(['a', 'copy', 'c'])
})

test('a step taken while a title is being edited is not reverted by the closing field', () => {
  const board = createBoard(fakeCore())
  board.rename(1, 'renamed')
  board.tap(1)
  board.tap(1)
  board.undo()
  board.commit(1, 'renamed')
  expect(titles(board, 1)).toEqual(['a', 'b', 'c'])
  board.redo()
  expect(titles(board, 1)).toEqual(['renamed', 'b', 'c'])
  board.tap(1)
  board.commit(1, 'typed again')
  expect(titles(board, 1)).toEqual(['typed again', 'b', 'c'])
})

test('a failed write leaves the board and says so', () => {
  const core = fakeCore()
  const board = createBoard({
    ...core,
    deleteCard: () => {
      throw new Error('locked')
    },
  })
  board.remove(1)
  expect(titles(board, 1)).toEqual(['a', 'b', 'c'])
  expect(board.get().notice).toBe('The change was not saved.')
})

test('the search finds a card, more matched words first', () => {
  const cards = ['fix slow grid', 'review native grid', 'ship small cache'].map((title) => ({ title }))
  expect(searchCards('native grid', cards, 20)[0]!.title).toBe('review native grid')
  expect(searchCards('cach', cards, 20).map((c) => c.title)).toEqual(['ship small cache'])
})
