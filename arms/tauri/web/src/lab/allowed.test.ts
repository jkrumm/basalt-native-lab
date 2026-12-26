import { describe, expect, test } from 'bun:test'
import { cardEntries } from '../routes/board/-card'
import { ACTIONS, allowed, CARD_ACTIONS, type Situation } from './actions'
import { COMMANDS } from './commands'
import { disabledIds } from './menu-state'

/** The card actions the task names: move, rename, duplicate, delete, set estimate, set due, sort. */
const NAMED = [
  'board.rename',
  'board.duplicate',
  'board.delete',
  'board.move-up',
  'board.move-down',
  'board.move-left',
  'board.move-right',
  'board.sort-estimate',
  'board.set-estimate',
  'board.set-due',
]

const middle = { index: 1, count: 3, column: 1, columns: 3 }
const at: Situation = { onBoard: true, busy: false, sorted: false, card: middle }
const off = (s: Partial<Situation>) => disabledIds({ ...at, ...s }).toSorted()

describe('where each card action is offered', () => {
  test('one declaration holds every named action with a title, a condition and a key', () => {
    expect(CARD_ACTIONS.map((a) => a.id).toSorted()).toEqual(NAMED.toSorted())
    for (const action of CARD_ACTIONS) {
      expect(action.label).toBeTruthy()
      expect(action.when).toBeTruthy()
      expect(action.menu).toBe('Board')
      expect(action.accelerator).toBeTruthy()
    }
  })

  test('the card menu offers all of them (rename is the card part own entry)', () => {
    const entries = cardEntries({ id: '1', core: 1, title: 't', label: 'l', estimate: null }, middle, false)
    expect(entries.map((e) => e.id).toSorted()).toEqual(NAMED.filter((id) => id !== 'board.rename').toSorted())
    for (const entry of entries) expect(entry.enabled?.(undefined as never)).toBe(true)
  })

  test('the palette lists all of them', () => {
    for (const id of NAMED) expect((COMMANDS.commands as Record<string, { listed?: boolean }>)[id]?.listed).toBe(true)
  })

  test('off the Board, or while a title or a dialog is open, none is allowed and nothing else is turned off', () => {
    expect(off({ onBoard: false })).toEqual(NAMED.toSorted())
    expect(off({ busy: true })).toEqual(NAMED.toSorted())
  })

  test('with no card selected only the board-wide sort stays', () => {
    expect(off({ card: null })).toEqual(NAMED.filter((id) => id !== 'board.sort-estimate').toSorted())
  })

  test('a move is off past an end, and up and down while the columns are sorted', () => {
    expect(off({})).toEqual([])
    expect(off({ card: { index: 0, count: 3, column: 0, columns: 3 } })).toEqual(['board.move-left', 'board.move-up'])
    expect(off({ card: { index: 2, count: 3, column: 2, columns: 3 } })).toEqual(['board.move-down', 'board.move-right'])
    expect(off({ sorted: true })).toEqual(['board.move-down', 'board.move-up'])
  })

  test('actions without a condition are always allowed', () => {
    for (const action of ACTIONS.filter((a) => !a.when)) expect(allowed(action, { ...at, onBoard: false })).toBe(true)
  })
})
