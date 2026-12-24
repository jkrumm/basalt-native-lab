import { afterAll, beforeEach, describe, expect, test } from 'bun:test'
import {
  ACCENTS,
  CONTRASTS,
  applyContrast,
  cycleAccent,
  cycleContrast,
  cycleDensity,
  cycleScheme,
  MATERIALS,
  material,
  toggleScheme,
  type Root,
} from './-state'

const saved = { document: globalThis.document, window: globalThis.window, localStorage: globalThis.localStorage }
const attrs = new Map<string, string>()
const root: Root = {
  getAttribute: (name) => attrs.get(name) ?? null,
  setAttribute: (name, value) => void attrs.set(name, value),
  removeAttribute: (name) => void attrs.delete(name),
}

beforeEach(() => {
  attrs.clear()
  const store = new Map<string, string>()
  Object.assign(globalThis, {
    // `setScheme` also repaints the `theme-color` metas; this page has none.
    document: { documentElement: root, cookie: '', querySelectorAll: () => [] },
    window: { matchMedia: () => ({ matches: false }) },
    localStorage: {
      getItem: (key: string) => store.get(key) ?? null,
      setItem: (key: string, value: string) => void store.set(key, value),
      removeItem: (key: string) => void store.delete(key),
    },
  })
})

afterAll(() => {
  Object.assign(globalThis, saved)
})

describe('glass', () => {
  test('is on until the reader picks solid', () => {
    expect(material.get()).toBe('glass')
    material.set('solid')
    expect(material.get()).toBe('solid')
    material.set(MATERIALS[0])
  })
})

describe('theme actions', () => {
  test('scheme cycles light, dark, system and owns data-theme', () => {
    cycleScheme()
    expect(attrs.get('data-theme')).toBe('light')
    cycleScheme()
    expect(attrs.get('data-theme')).toBe('dark')
    cycleScheme()
    expect(attrs.has('data-theme')).toBe(false)
  })

  test('accent walks the shipped accents and clears data-accent at the base', () => {
    const seen = ACCENTS.map(() => {
      cycleAccent()
      return attrs.get('data-accent') ?? ACCENTS[0]
    })
    expect(seen).toEqual(['violet', 'rose', 'orange', 'green', 'teal', 'blue'])
    expect(attrs.has('data-accent')).toBe(false)
  })

  test('density cycles normal, dense, comfortable and owns data-density', () => {
    cycleDensity()
    expect(attrs.get('data-density')).toBe('dense')
    cycleDensity()
    expect(attrs.get('data-density')).toBe('comfortable')
    cycleDensity()
    expect(attrs.get('data-density')).toBe('normal')
  })

  test('contrast cycles follow, more, off and owns data-contrast', () => {
    cycleContrast()
    expect(attrs.get('data-contrast')).toBe('more')
    cycleContrast()
    expect(attrs.get('data-contrast')).toBe('off')
    cycleContrast()
    expect(attrs.has('data-contrast')).toBe(false)
  })
})

describe('the header switch', () => {
  test('flips light and dark from the scheme it shows', () => {
    toggleScheme()
    expect(attrs.get('data-theme')).toBe('dark')
    toggleScheme()
    expect(attrs.get('data-theme')).toBe('light')
  })

  test('from system it goes to the opposite of the system scheme', () => {
    Object.assign(globalThis.window, { matchMedia: () => ({ matches: true }) })
    toggleScheme()
    expect(attrs.get('data-theme')).toBe('light')
  })
})

describe('contrast follow', () => {
  test('sets the attribute only while the system asks for more', () => {
    applyContrast('follow', root, true)
    expect(attrs.get('data-contrast')).toBe('more')
    applyContrast('follow', root, false)
    expect(attrs.has('data-contrast')).toBe(false)
  })

  test('off stays off while the system asks for more', () => {
    applyContrast('off', root, true)
    expect(attrs.get('data-contrast')).toBe('off')
  })

  test('the three values are the ones the control offers', () => {
    expect([...CONTRASTS]).toEqual(['follow', 'more', 'off'])
  })
})
