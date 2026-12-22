import { describe, expect, test } from 'bun:test'
import { host, run } from './commands'

describe('Cmd-A', () => {
  test('selects the photos on the grid and selects text otherwise', () => {
    const calls: string[] = []
    let onGrid = true
    const original = globalThis.document
    const frame = globalThis.requestAnimationFrame
    Reflect.set(globalThis, 'requestAnimationFrame', () => 0)
    Reflect.set(globalThis, 'document', {
      activeElement: null,
      execCommand: (command: string) => calls.push(command),
    })
    host.selectAllPhotos = () => onGrid
    try {
      run('photos.select-all')
      expect(calls).toEqual([])
      onGrid = false
      run('photos.select-all')
      expect(calls).toEqual(['selectAll'])
    } finally {
      host.selectAllPhotos = () => false
      Reflect.set(globalThis, 'document', original)
      Reflect.set(globalThis, 'requestAnimationFrame', frame)
    }
  })
})
