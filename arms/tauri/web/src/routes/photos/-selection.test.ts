import { describe, expect, test } from 'bun:test'
import { EMPTY_SELECTION, selectionReducer, type Selection, type SelectionAction } from './-selection'

const all = ['a', 'b', 'c', 'd', 'e']
const run = (...actions: SelectionAction[]): Selection => actions.reduce(selectionReducer, EMPTY_SELECTION)
const pick = (index: number, mods: { shift?: boolean; toggle?: boolean } = {}): SelectionAction => ({
  type: 'pick',
  all,
  index,
  ...mods,
})

describe('selection', () => {
  test('a click selects one photo', () => {
    expect([...run(pick(1), pick(3)).ids]).toEqual(['d'])
  })

  test('shift ranges from the anchor, in both directions', () => {
    expect([...run(pick(3), pick(1, { shift: true })).ids]).toEqual(['b', 'c', 'd'])
    expect([...run(pick(1), pick(3, { shift: true }), pick(0, { shift: true })).ids]).toEqual(['a', 'b'])
  })

  test('cmd toggles one and keeps the rest', () => {
    const state = run(pick(0), pick(2, { toggle: true }), pick(0, { toggle: true }))
    expect([...state.ids]).toEqual(['c'])
    expect(state.cursor).toBe(0)
  })

  test('a viewed photo becomes the selection and the cursor', () => {
    const state = run(pick(1), { type: 'view', all, index: 2 })
    expect([...state.ids]).toEqual(['c'])
    expect(state.cursor).toBe(2)
  })

  test('viewing keeps a selection of several and only moves the cursor', () => {
    const state = run(pick(0), pick(2, { shift: true }), { type: 'view', all, index: 4 })
    expect([...state.ids]).toEqual(['a', 'b', 'c'])
    expect(state.cursor).toBe(4)
  })

  test('select all takes every id', () => {
    expect(run({ type: 'all', all }).ids.size).toBe(5)
  })

  test('an index outside the catalogue changes nothing', () => {
    expect(run(pick(9))).toBe(EMPTY_SELECTION)
  })
})
