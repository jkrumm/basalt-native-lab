/**
 * The commands of the arm: every id of `actions.json` once, run by the palette and by the native menu. A native item
 * emits its id as `lab-action`; `useNativeActions` finds it here. The key equivalents belong to the native menu
 * (`accelerator` in the table), except Cmd-A: `photos.select-all` takes its chord here (PAGE_CHORDS) and runs at the keydown,
 * not a menu round trip later.
 */
import { defineCommands } from 'basalt-ui/shell'
import { useEffect } from 'react'
import { board } from '../routes/board/-board'
import { ACTIONS, type ActionRow } from './actions'
import { invoke, listen } from './native'
import { boardView } from '../routes/board/-store'
import { cycleAccent, cycleContrast, cycleDensity, cycleMaterial, cycleScheme } from '../routes/theme/-state'
import { react } from './port'

/** What the layout and the Photos screen lend the commands; set while they are mounted. */
export const host = {
  navigate: (_to: string) => {},
  openPalette: () => {},
  photos: (_id: string) => {},
  reader: (_id: string) => {},
  /** Selects every photo; false when the grid is not what the reader is looking at. */
  selectAllPhotos: (): boolean => false,
}

/**
 * Cmd-A has one owner, this command (the Edit menu holds no Select All): in a text field or away from the grid it does
 * what the predefined item did.
 */
function selectAll(): void {
  const typing = document.activeElement?.closest('input, textarea, [contenteditable="true"]')
  if (typing || !host.selectAllPhotos()) document.execCommand('selectAll')
}

/** The ids that are no screen: the theme steps own the look, the board its changes, Rust the measurement runner and the exit. */
const OTHER: Record<string, () => void | Promise<void>> = {
  'theme.scheme': cycleScheme,
  'theme.contrast': cycleContrast,
  'theme.accent.next': cycleAccent,
  'theme.density': cycleDensity,
  'theme.glass': cycleMaterial,
  'app.palette': () => host.openPalette(),
  'board.sort-estimate': () => boardView.toggleSort(),
  'board.move-left': () => board.moveLeft(),
  'board.move-right': () => board.moveRight(),
  'edit.undo': () => board.undo(),
  'edit.redo': () => board.redo(),
  'board.rename': () => board.rename(),
  'board.duplicate': () => board.duplicate(),
  'board.delete': () => board.delete(),
  'board.move-up': () => board.moveUp(),
  'board.move-down': () => board.moveDown(),
  'lab.run-measurement': () => void invoke('lab_run_action', { id: 'lab.run-measurement' }),
  'app.quit': () => void invoke('lab_run_action', { id: 'app.quit' }),
}

function behaviour(action: ActionRow): () => void | Promise<void> {
  const { route } = action
  if (route) return () => host.navigate(route)
  if (action.id === 'photos.select-all') return selectAll
  if (action.id.startsWith('photos.')) return () => host.photos(action.id)
  if (action.id.startsWith('reader.')) return () => host.reader(action.id)
  const other = OTHER[action.id]
  if (!other) throw new Error(`action ${action.id} has no behaviour`)
  return other
}

const RUN = new Map(ACTIONS.map((a) => [a.id, behaviour(a)]))

export function run(id: string): void {
  const behave = RUN.get(id)
  if (behave) react(behave)
}

/**
 * A pick in the native menu. Its Edit items are also Cmd-Z in a text field, where they undo the typing; the same
 * command picked in the palette, whose own search field has focus then, is the board's.
 */
export function runFromMenu(id: string): void {
  const history = id === 'edit.undo' ? 'undo' : id === 'edit.redo' ? 'redo' : null
  const focused = document.activeElement
  const typing = focused instanceof HTMLInputElement || focused instanceof HTMLTextAreaElement
  if (history && typing) {
    document.execCommand(history)
    return
  }
  // The bare arrow items take their key before the field sees it: a field that has focus keeps its caret moving.
  const step = id === 'photos.prev' ? -1 : id === 'photos.next' ? 1 : 0
  if (step && typing) {
    moveCaret(focused, step)
    return
  }
  run(id)
}

/** The field's caret one character left (-1) or right (1): a selection collapses to the side it moves toward. */
export function moveCaret(field: CaretField, step: -1 | 1): void {
  const { selectionStart: start, selectionEnd: end, value } = field
  if (start === null || end === null) return
  const at = start !== end ? (step < 0 ? start : end) : Math.min(Math.max(step < 0 ? start - 1 : end + 1, 0), value.length)
  field.setSelectionRange(at, at)
}

type CaretField = Pick<HTMLInputElement, 'value' | 'selectionStart' | 'selectionEnd'> & Pick<HTMLInputElement, 'setSelectionRange'>

/** The chord the page binds; every other key is the native menu's. A chord with Mod fires inside a text field too. */
const PAGE_CHORDS: Record<string, 'Mod+A'> = { 'photos.select-all': 'Mod+A' }

export const COMMANDS = defineCommands(
  Object.fromEntries(
    ACTIONS.map((a) => [
      a.id,
      { label: a.label, group: a.menu, kind: 'Action', listed: a.id !== 'app.palette', run: () => run(a.id), ...chordOf(a.id) },
    ]),
  ),
)

function chordOf(id: string): { chord?: 'Mod+A' } {
  const chord = PAGE_CHORDS[id]
  return chord === undefined ? {} : { chord }
}

/** Lends the commands the layout's `navigate` and its palette. Mount once, inside the shell. */
export function useBindHost(navigate: (to: string) => void, openPalette: () => void): void {
  useEffect(() => {
    host.navigate = navigate
    host.openPalette = openPalette
  }, [navigate, openPalette])
}

/** Runs the command of every menu item the user picks. Mount once, inside the shell. */
export function useNativeActions(): void {
  useEffect(() => {
    const off = listen<string>('lab-action', runFromMenu)
    return () => void off.then((stop) => stop())
  }, [])
}
