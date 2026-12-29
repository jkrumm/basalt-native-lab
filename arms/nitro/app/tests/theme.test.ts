import { expect, test } from 'bun:test'
import { ACCENTS, INITIAL, ROLES, rolesOf, setId } from '../src/theme/tokens'

test('scheme and contrast pick the right set', () => {
  const pick = (scheme: 'light' | 'dark' | 'system', contrast: 'on' | 'off' | 'system', dark = false, system = false) =>
    setId({ ...INITIAL, scheme, contrast }, dark, system)
  expect(pick('light', 'off', true, true)).toBe('light')
  expect(pick('dark', 'on')).toBe('dark-contrast')
  expect(pick('system', 'system', true, false)).toBe('dark')
  expect(pick('system', 'system', false, true)).toBe('light-contrast')
})

test('an accent replaces its roles and the default restores them', () => {
  expect(ACCENTS).toEqual(['blue', 'violet', 'rose', 'orange', 'green', 'teal'])
  expect(ROLES).toHaveLength(29)
  expect(rolesOf('light', 'violet')['brand.brand-fill']).toBe('#8856d2')
  expect(rolesOf('light', 'violet')['status.info']).toBe('#7343bd')
  expect(rolesOf('light', 'blue')['brand.brand-fill']).toBe('#4374a6')
  expect(Object.keys(rolesOf('dark-contrast', 'rose'))).toEqual(ROLES)
})
