import { describe, expect, test } from 'bun:test'
import { boardView } from './-store'

describe('reveal', () => {
  test('passes undefined before the id, so Board scrolls to the same card again', async () => {
    for (let ask = 0; ask < 2; ask++) {
      boardView.reveal(7)
      expect(boardView.get().reveal).toBeUndefined()
      await new Promise((resolve) => setTimeout(resolve))
      expect(boardView.get().reveal).toBe('7')
    }
    expect(boardView.get().selected).toBe(7)
  })

  test('the Board leaving drops it, so it does not scroll again on its next mount', () => {
    boardView.clearReveal()
    expect(boardView.get().reveal).toBeUndefined()
  })
})
