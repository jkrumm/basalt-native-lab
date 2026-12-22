import { GlobalRegistrator } from '@happy-dom/global-registrator'
import { afterAll, beforeAll, describe, expect, test } from 'bun:test'
import { parseSeries } from '../../queries/reader'
import { findRanges } from './-matches'

beforeAll(() => GlobalRegistrator.register())
afterAll(() => GlobalRegistrator.unregister())

/** `[tag, ...children]`, a string is a text node. */
type Node_ = string | [string, ...Node_[]]

const build = (spec: Node_): Node => {
  if (typeof spec === 'string') return document.createTextNode(spec)
  const [tag, ...children] = spec
  const element = document.createElement(tag)
  element.append(...children.map(build))
  return element
}

const fixture = (...children: Node_[]) => build(['div', ...children]) as HTMLElement

describe('findRanges', () => {
  test('finds three ranges in a paragraph holding the word three times', () => {
    const root = fixture(['p', 'Rust is fast. rust is safe, and ', ['em', 'RU'], 'ST is ', ['code', 'fun'], '.'])
    const ranges = findRanges(root, 'rust')
    expect(ranges.map((r) => r.toString().toLowerCase())).toEqual(['rust', 'rust', 'rust'])
  })

  test('takes the query literally and never matches across blocks', () => {
    const root = fixture(['p', 'a.b ab'], ['p', 'ru'], ['p', 'st'])
    expect(findRanges(root, 'a.b')).toHaveLength(1)
    expect(findRanges(root, 'rust')).toHaveLength(0)
    expect(findRanges(root, '')).toHaveLength(0)
  })
})

describe('parseSeries', () => {
  test('returns the 365 points of the corpus series', async () => {
    const csv = await Bun.file(new URL('../../../../../../dataset/reader/series.csv', import.meta.url)).text()
    const rows = csv
      .trim()
      .split('\n')
      .slice(1)
      .map((line) => {
        const [date, value] = line.split(',')
        return { date: date!, value: Number(value) }
      })
    const points = parseSeries(rows)
    expect(points).toHaveLength(365)
    expect(points[0]!.day.toISOString()).toBe('2026-01-01T00:00:00.000Z')
  })
})
