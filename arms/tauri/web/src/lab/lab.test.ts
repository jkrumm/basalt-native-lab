import { describe, expect, test } from 'bun:test'
import table from '../../../actions.json'
import { ACTION_IDS } from './actions'
import { COMMANDS } from './commands'
import { initImages, thumbSrc } from './image'

describe('actions', () => {
  test('the palette registers exactly the ids of actions.json', () => {
    const registered = Object.keys(COMMANDS.commands).sort()
    expect(registered).toEqual(table.actions.map((a) => a.id).sort())
    expect(ACTION_IDS).toEqual(table.actions.map((a) => a.id))
  })

  test('the screens, the theme, photo and board actions, the measurement runner and quit are all there', () => {
    expect(ACTION_IDS).toEqual([
      'screen.photos',
      'screen.board',
      'screen.reader',
      'screen.theme',
      'screen.due',
      'theme.scheme',
      'theme.contrast',
      'theme.accent.next',
      'theme.density',
      'theme.glass',
      'app.palette',
      'edit.undo',
      'edit.redo',
      'board.rename',
      'board.duplicate',
      'board.delete',
      'board.move-up',
      'board.move-down',
      'board.move-left',
      'board.move-right',
      'board.sort-estimate',
      'board.set-estimate',
      'board.set-due',
      'lab.run-measurement',
      'app.quit',
      'photos.next',
      'photos.prev',
      'photos.zoom',
      'photos.select-all',
      'photos.info',
      'reader.find',
    ])
  })

  test('the screens take Cmd-1 to Cmd-4 and the theme actions their chords', () => {
    const keys = Object.fromEntries(table.actions.map((a) => [a.id, 'accelerator' in a ? a.accelerator : undefined]))
    expect(keys['screen.photos']).toBe('CmdOrCtrl+1')
    expect(keys['screen.theme']).toBe('CmdOrCtrl+4')
    expect(keys['theme.scheme']).toBe('CmdOrCtrl+Shift+L')
    expect(keys['theme.contrast']).toBe('CmdOrCtrl+Shift+K')
    expect(keys['theme.accent.next']).toBe('CmdOrCtrl+Shift+A')
    expect(keys['theme.density']).toBe('CmdOrCtrl+Shift+D')
  })

  test('every action has a key equivalent in the table (SH4) and no two share one', () => {
    const keys = table.actions.map((a) => ('accelerator' in a ? a.accelerator : undefined))
    expect(keys.every((k) => typeof k === 'string')).toBe(true)
    expect(new Set(keys).size).toBe(keys.length)
  })

  test('no command binds a chord: the native menu owns the key equivalents', () => {
    for (const entry of COMMANDS.entries.filter((e) => !e.builtin)) expect(entry.steps).toHaveLength(0)
  })
})

describe('thumbSrc', () => {
  test('refuses before the origin is known', () => {
    expect(() => thumbSrc('a', 100)).toThrow()
  })

  test('joins the origin Rust gave with the photo and its size', async () => {
    await initImages('lab://localhost')
    expect(thumbSrc('abc', 256.4)).toBe('lab://localhost/thumb/abc/256')
    await initImages('http://lab.localhost')
    expect(thumbSrc('a b', 64)).toBe('http://lab.localhost/thumb/a%20b/64')
  })
})
