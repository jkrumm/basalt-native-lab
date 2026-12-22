import { describe, expect, test } from 'bun:test'
import { moveCaret } from './commands'

function field(value: string, start: number, end = start) {
  return {
    value,
    selectionStart: start as number | null,
    selectionEnd: end as number | null,
    setSelectionRange(s: number, e: number) {
      this.selectionStart = s
      this.selectionEnd = e
    },
  }
}

describe('moveCaret', () => {
  test('one character left and right from a collapsed caret', () => {
    const f = field('abcd', 2)
    moveCaret(f, -1)
    expect([f.selectionStart, f.selectionEnd]).toEqual([1, 1])
    moveCaret(f, 1)
    moveCaret(f, 1)
    expect([f.selectionStart, f.selectionEnd]).toEqual([3, 3])
  })

  test('stops at both ends of the value', () => {
    const start = field('abcd', 0)
    moveCaret(start, -1)
    expect(start.selectionStart).toBe(0)
    const end = field('abcd', 4)
    moveCaret(end, 1)
    expect(end.selectionStart).toBe(4)
  })

  test('a selection collapses to the side it moves toward', () => {
    const left = field('abcd', 1, 3)
    moveCaret(left, -1)
    expect([left.selectionStart, left.selectionEnd]).toEqual([1, 1])
    const right = field('abcd', 1, 3)
    moveCaret(right, 1)
    expect([right.selectionStart, right.selectionEnd]).toEqual([3, 3])
  })

  test('a field with no selection (a number or email input) is left alone', () => {
    const f = field('12', null as unknown as number)
    f.selectionStart = null
    f.selectionEnd = null
    moveCaret(f, 1)
    expect(f.selectionStart).toBeNull()
  })
})
