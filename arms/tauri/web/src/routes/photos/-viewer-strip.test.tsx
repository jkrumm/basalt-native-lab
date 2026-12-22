import { GlobalRegistrator } from '@happy-dom/global-registrator'
import { afterAll, beforeAll, describe, expect, test } from 'bun:test'
import { installDomShims } from 'basalt-ui/testing'

const ids = Array.from({ length: 10_000 }, (_, i) => `id${i}`)

beforeAll(() => {
  GlobalRegistrator.register()
  installDomShims()
  Reflect.set(globalThis, 'IS_REACT_ACT_ENVIRONMENT', true)
})

afterAll(async () => {
  Reflect.deleteProperty(globalThis, 'IS_REACT_ACT_ENVIRONMENT')
  await GlobalRegistrator.unregister()
})

describe('PhotoViewer filmstrip', () => {
  test('a drag along the strip changes the photo one way per direction, and the counter follows', async () => {
    const { act, useState } = await import('react')
    const { createRoot } = await import('react-dom/client')
    const { initImages } = await import('../../lab/image')
    const { PhotoViewer } = await import('./-viewer')
    await initImages('lab://localhost')

    const seen: number[] = []
    function Harness() {
      const [index, setIndex] = useState(10)
      return (
        <PhotoViewer
          ids={ids}
          index={index}
          onIndexChange={(next) => {
            seen.push(next)
            setIndex(next)
          }}
          onClose={() => {}}
          registerZoom={() => {}}
          onInfo={() => {}}
          info={null}
        />
      )
    }
    const element = document.body.appendChild(document.createElement('div'))
    const root = createRoot(element)
    await act(async () => root.render(<Harness />))

    /** Drags from the shown thumbnail by `dx` px, ending in the click a mouse drag ends with. */
    const drag = async (dx: number) => {
      const thumb = document.querySelector('[aria-current="true"] img')!
      const fire = async (type: string, x: number, buttons: number) => {
        const init = { bubbles: true, isPrimary: true, pointerId: 1, button: 0, buttons, clientX: x }
        await act(async () => {
          thumb.dispatchEvent(new PointerEvent(type, init))
        })
      }
      await fire('pointerdown', 500, 1)
      await fire('pointermove', 500 + dx / 2, 1)
      await fire('pointermove', 500 + dx, 1)
      await fire('pointerup', 500 + dx, 0)
      await fire('click', 500 + dx, 0)
    }

    await drag(-128)
    expect(seen.at(-1)).toBe(12)
    expect(seen.every((i) => i >= 10)).toBe(true)
    expect(document.body.textContent).toContain('13 of 10,000')

    seen.length = 0
    await drag(192)
    expect(seen.at(-1)).toBe(9)
    expect(seen.every((i) => i <= 12)).toBe(true)
    expect(document.body.textContent).toContain('10 of 10,000')

    await act(async () => root.unmount())
  })
})
