import { GlobalRegistrator } from '@happy-dom/global-registrator'
import { afterAll, beforeAll, describe, expect, test } from 'bun:test'
import { installDomShims } from 'basalt-ui/testing'

const ids = Array.from({ length: 10_000 }, (_, i) => `id${i}`)

// happy-dom lays nothing out: the list is given the size of the app's window.
const size = { clientWidth: 1000, offsetWidth: 1000, clientHeight: 700, offsetHeight: 700 }

beforeAll(() => {
  GlobalRegistrator.register()
  installDomShims()
  for (const [key, value] of Object.entries(size)) {
    Object.defineProperty(HTMLElement.prototype, key, { configurable: true, get: () => value })
  }
  Reflect.set(globalThis, 'IS_REACT_ACT_ENVIRONMENT', true)
})

afterAll(async () => {
  Reflect.deleteProperty(globalThis, 'IS_REACT_ACT_ENVIRONMENT')
  await GlobalRegistrator.unregister()
})

describe('PhotoGrid', () => {
  test('mounts 10,000 photos with fewer than 300 images, and a click picks one', async () => {
    const { act } = await import('react')
    const { createRoot } = await import('react-dom/client')
    const { initImages } = await import('../../lab/image')
    const { PhotoGrid } = await import('./-grid')
    await initImages('lab://localhost')

    const picks: unknown[] = []
    const element = document.body.appendChild(document.createElement('div'))
    const root = createRoot(element)
    await act(async () => {
      root.render(
        <PhotoGrid
          ids={ids}
          selected={new Set(['id1'])}
          cursor={null}
          reveal={null}
          onPick={(index, modifiers) => picks.push([index, modifiers])}
          onOpen={() => {}}
          onReady={() => {}}
        />,
      )
    })

    const images = element.querySelectorAll('img')
    expect(images.length).toBeGreaterThan(20)
    expect(images.length).toBeLessThan(300)
    expect(images[1]!.getAttribute('aria-selected')).toBe('true')
    expect(images[0]!.getAttribute('src')).toStartWith('lab://localhost/thumb/id0/')

    await act(async () => {
      images[2]!.dispatchEvent(new MouseEvent('click', { bubbles: true, shiftKey: true }))
    })
    expect(picks).toEqual([[2, { shift: true, toggle: false }]])
    await act(async () => root.unmount())
  })
})
