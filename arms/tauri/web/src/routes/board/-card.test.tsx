import { GlobalRegistrator } from '@happy-dom/global-registrator'
import { afterAll, beforeAll, expect, mock, test } from 'bun:test'
import { installDomShims } from 'basalt-ui/testing'

const ops: unknown[] = []

beforeAll(() => {
  GlobalRegistrator.register()
  installDomShims()
  Reflect.set(globalThis, 'IS_REACT_ACT_ENVIRONMENT', true)
})

afterAll(async () => {
  Reflect.deleteProperty(globalThis, 'IS_REACT_ACT_ENVIRONMENT')
  await GlobalRegistrator.unregister()
})

test('a card that unmounts with an edited title field saves the draft', async () => {
  mock.module('./-board', () => ({ board: { run: (op: unknown) => ops.push(op) } }))
  // happy-dom runs no animation: the selection's spring would be cancelled mid-flight at unmount.
  const { MotionGlobalConfig } = await import('motion/react')
  MotionGlobalConfig.skipAnimations = true
  const { act } = await import('react')
  const { createRoot } = await import('react-dom/client')
  const { CardView } = await import('./-card')
  const { boardView } = await import('./-store')

  const root = createRoot(document.body.appendChild(document.createElement('div')))
  await act(async () => boardView.edit(7))
  await act(async () => {
    root.render(<CardView card={{ id: '7', core: 7, title: 'Old', label: 'Bug', estimate: null }} move={'static' as never} />)
  })

  const field = document.querySelector('input')!
  await act(async () => {
    Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'value')!.set!.call(field, 'New')
    field.dispatchEvent(new Event('input', { bubbles: true }))
  })
  await act(async () => root.unmount())

  expect(ops).toEqual([{ op: 'rename', id: 7, title: 'New' }])
  expect(boardView.get().editing).toBeNull()
})
