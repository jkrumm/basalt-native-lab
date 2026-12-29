import { expect, test } from 'bun:test'
import { readdirSync, readFileSync } from 'node:fs'
import { contents, findMatches, parseChapters } from '../src/reader/document'
import { marksOf } from '../src/reader/find'
import { highlight } from '../src/reader/highlight'
import { dayAt, linePath, months } from '../src/reader/series'

const root = new URL('../../../../dataset/reader/', import.meta.url)
const chapters = readdirSync(new URL('chapters/', root))
  .sort()
  .map((name) => readFileSync(new URL(`chapters/${name}`, root), 'utf8'))
const sections = parseChapters(chapters)

test('the whole corpus is cut into sections small enough for one row each', () => {
  expect(sections.length).toBeGreaterThan(chapters.length)
  expect(Math.max(...sections.map((one) => one.plain.length))).toBeLessThan(30_000)
  const words = sections.reduce((sum, one) => sum + one.plain.split(/\s+/).length, 0)
  expect(words).toBeGreaterThan(45_000)
  // No markup or escaped entity is left in the prose.
  const prose = sections.flatMap((one) => one.segments.filter((run) => !run.block && !run.inline)).map((run) => run.text).join('')
  expect(prose).not.toMatch(/\*\*|\]\(|&(amp|lt|gt|quot|#39);/)
})

test('contents lists the level 1 and 2 headings, and an entry jumps to the section that starts with it', () => {
  const entries = contents(sections)
  expect(entries.length).toBeGreaterThanOrEqual(chapters.length)
  for (const entry of entries) expect(sections[entry.section]!.plain.startsWith(entry.title)).toBe(true)
})

test('find counts every hit over the shown text, across markup and a source line break', () => {
  const small = parseChapters(['# One\n\nA `Vec` of\n[the items](x.html) and vec of THE items.'])
  expect(findMatches(small, 'vec of the items')).toHaveLength(2)
  expect(findMatches(small, '')).toEqual([])
  const hits = findMatches(sections, 'the compiler')
  // The raw source misses a hit that markup splits, so the shown text is what counts.
  const shown = sections.map((one) => one.plain.toLowerCase()).join('\n')
  expect(hits.length).toBe(shown.split('the compiler').length - 1)
  expect(hits.length).toBeGreaterThan(30)
  const find = { query: 'the compiler', matches: hits, current: 0, jump: 3 }
  const marked = marksOf(find, hits[0]!.section)
  expect(marked).toMatchObject({ current: 0, jump: 3 })
  expect(marksOf(find, hits.at(-1)!.section)).toMatchObject({ current: -1, jump: 0 })
  expect(sections[hits[0]!.section]!.plain.slice(marked.marks[0], marked.marks[0]! + marked.marks[1]!).toLowerCase()).toBe('the compiler')
})

test('Rust and TypeScript are highlighted, another language stays ink', () => {
  for (const [code, language] of [['fn main() { let x = "a"; }', 'rust,ignore'], ['const x: number = 1', 'typescript']] as const) {
    const stretches = highlight(code, language)
    expect(stretches.map((one) => one.text).join('')).toBe(code)
    expect(stretches.some((one) => one.tint === 'keyword')).toBe(true)
  }
  expect(highlight('ls -a', 'console')).toEqual([{ text: 'ls -a', tint: 'ink' }])
})

test('the chart covers 365 days and a finger reads the nearest one', () => {
  const days = readFileSync(new URL('series.csv', root), 'utf8')
    .trim()
    .split('\n')
    .slice(1)
    .map((line) => ({ date: line.split(',')[0]!, value: Number(line.split(',')[1]) }))
  expect(days).toHaveLength(365)
  expect(linePath(days, { width: 300, height: 100 }).split('L')).toHaveLength(365)
  expect(months(days)).toHaveLength(12)
  expect([dayAt(-5, 300, 365), dayAt(150, 300, 365), dayAt(400, 300, 365)]).toEqual([0, 182, 364])
})
