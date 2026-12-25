import { afterAll, beforeAll, describe, expect, test } from 'bun:test'
import { FIT, actualScale, clampZoom, fitScale, zoomAt } from './-viewer'
import { licenceName } from './-info'

const image = { width: 1024, height: 768 }
const box = { width: 800, height: 400 }

const realWindow = globalThis.window

function atDevicePixelRatio(ratio: number): void {
  Reflect.set(globalThis, 'window', { devicePixelRatio: ratio })
}

beforeAll(() => atDevicePixelRatio(1))
afterAll(() => Reflect.set(globalThis, 'window', realWindow))

describe('zoom', () => {
  test('at devicePixelRatio 2, 1:1 is half a CSS pixel per image pixel, in the clamp too', () => {
    atDevicePixelRatio(2)
    const large = { width: 4000, height: 3000 }
    expect(actualScale()).toBe(0.5)
    expect(zoomAt(FIT, actualScale(), { x: 0, y: 0 }, large, box).scale).toBe(0.5)
    expect(zoomAt(FIT, 4, { x: 0, y: 0 }, large, box).scale).toBe(0.5)
    atDevicePixelRatio(1)
  })

  test('fit is the smaller ratio', () => {
    expect(fitScale(image, box)).toBeCloseTo(400 / 768)
  })

  test('1:1 is one image pixel per CSS pixel and never more', () => {
    expect(zoomAt(FIT, 1, { x: 0, y: 0 }, image, box).scale).toBe(1)
    expect(zoomAt(FIT, 4, { x: 0, y: 0 }, image, box).scale).toBe(1)
  })

  test('zooming back to fit drops the pan', () => {
    expect(zoomAt({ scale: 1, x: 40, y: 40 }, 0.1, { x: 0, y: 0 }, image, box)).toEqual(FIT)
  })

  test('the point under the pointer stays where it is', () => {
    const zoom = zoomAt(FIT, 1, { x: 100, y: 50 }, image, box)
    const fit = fitScale(image, box)
    expect((100 - zoom.x) / zoom.scale!).toBeCloseTo(100 / fit)
    expect((50 - zoom.y) / zoom.scale!).toBeCloseTo(50 / fit)
  })

  test('a pan stops at the edges of the photo', () => {
    expect(clampZoom({ scale: 1, x: 999, y: -999 }, image, box)).toEqual({ scale: 1, x: 112, y: -184 })
  })
})

describe('licenceName', () => {
  test('names a Creative Commons licence and keeps anything else', () => {
    expect(licenceName('https://creativecommons.org/licenses/by/2.0/')).toBe('CC BY 2.0')
    expect(licenceName('https://example.com/terms')).toBe('https://example.com/terms')
  })
})
