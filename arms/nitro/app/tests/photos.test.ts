import { expect, test } from 'bun:test'
import type { LabPhoto } from 'app-labnative'
import { cellSide, columnCount, GAP, PhotoStore, rows, scrubIndex, STRIP_PITCH, swipeStep, tappedIndex, webLink } from '../src/photos/model'

const photo = (index: number): LabPhoto => ({ id: `p${index}`, title: `Photo ${index}`, author: index === 1 ? 'Ada' : 'Ben', authorUrl: '', licence: '', landingUrl: '' })
const catalogue = Array.from({ length: 10_000 }, (_, index) => photo(index))

test('the column count follows the width, and the cells fill it at 96 pt or more', () => {
  expect([320, 393, 430, 852].map(columnCount)).toEqual([3, 4, 4, 8])
  for (const width of [320, 393, 852]) {
    const columns = columnCount(width)
    const side = cellSide(width, columns)
    expect(side).toBeGreaterThanOrEqual(96)
    expect(side * columns + GAP * (columns - 1)).toBeCloseTo(width)
  }
  expect(columnCount(50)).toBe(1)
})

test('the grid is one list row per row of cells, each row keyed by its first photo', () => {
  const grid = rows(catalogue, 4)
  expect(grid.length).toBe(2500)
  expect(grid.flatMap((row) => row.photos)).toEqual(catalogue)
  expect(grid[1]!.key).toBe('p4')
  expect(rows(catalogue.slice(0, 5), 4).map((row) => row.photos.length)).toEqual([4, 1])
})

test('a tap opens, a tap in select mode toggles, and leaving the mode drops the selection', () => {
  const store = new PhotoStore()
  store.show(catalogue)
  expect(store.tap('p2')).toBe(true)
  expect(store.current).toBe('p2')
  store.toggleSelecting()
  expect([store.tap('p1'), store.tap('p3'), store.tap('p1')]).toEqual([false, false, false])
  expect([...store.selection]).toEqual(['p3'])
  store.toggleSelecting()
  expect(store.selection.size).toBe(0)
})

test('the search keeps what matches, and drops the selection and the current photo it hides', () => {
  const store = new PhotoStore()
  store.show(catalogue)
  store.toggleSelecting()
  store.tap('p1')
  store.tap('p2')
  store.view('p2')
  store.filter('ada')
  expect(store.visible.map((one) => one.id)).toEqual(['p1'])
  expect([...store.selection]).toEqual(['p1'])
  expect(store.current).toBeUndefined()
  expect(store.position('p1')).toBe(0)
})

test('the strip scrubs one photo a pitch and a tap picks the one under it, both held inside the ends', () => {
  expect(scrubIndex(0, -14.5 * STRIP_PITCH, 10_000)).toBe(14)
  expect(scrubIndex(3, 10 * STRIP_PITCH, 10_000)).toBe(0)
  expect(tappedIndex(5, 200 + 2 * STRIP_PITCH, 400, 10_000)).toBe(7)
  expect(tappedIndex(0, 0, 400, 10_000)).toBe(0)
})

test('a third of the page or a flick turns it, never past an end', () => {
  expect(swipeStep(-200, 0, 390, 5, 10)).toBe(1)
  expect(swipeStep(40, 900, 390, 5, 10)).toBe(-1)
  expect(swipeStep(-40, 900, 390, 5, 10)).toBe(0)
  expect(swipeStep(200, 0, 390, 0, 10)).toBe(0)
  expect(swipeStep(-200, 0, 390, 9, 10)).toBe(0)
})

test('only a web address opens', () => {
  expect(webLink('https://example.com/a')).toBe('https://example.com/a')
  expect(webLink('file:///etc/hosts')).toBeUndefined()
})
