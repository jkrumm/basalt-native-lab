import { GlobalRegistrator } from '@happy-dom/global-registrator'
import { afterAll, beforeAll, expect, test } from 'bun:test'

beforeAll(() => GlobalRegistrator.register())
afterAll(() => GlobalRegistrator.unregister())

test('a screen command blurs the open field before it navigates, so the field saves', async () => {
  const { host, run } = await import('./commands')
  const { ACTIONS } = await import('./actions')
  const seen: string[] = []
  const field = document.body.appendChild(document.createElement('input'))
  field.addEventListener('blur', () => seen.push('blur'))
  host.navigate = (to) => seen.push(to)
  field.focus()

  const screen = ACTIONS.find((action) => action.route)!
  run(screen.id)

  expect(seen).toEqual(['blur', screen.route!])
})
