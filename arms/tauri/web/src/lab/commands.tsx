/**
 * The commands of the arm: every id of `actions.json` once, run by the palette and by the native menu. A native item
 * emits its id as `lab-action`; `useNativeActions` finds it here. The key equivalents belong to the native menu
 * (`accelerator` in the table), so no command carries a chord: a second binding would fire the action twice.
 */
import { defineCommands } from 'basalt-ui/shell'
import { useEffect } from 'react'
import { board } from '../routes/board/-board'
import { ACTIONS, type ActionRow } from './actions'
import { invoke, listen } from './native'
import { cycleAccent, cycleContrast, cycleDensity, cycleScheme } from '../routes/theme/-state'
import { react } from './port'

/** What the layout and the Photos screen lend the commands; set while they are mounted. */
export const host = {
  navigate: (_to: string) => {},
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

/** A focused text field keeps its own undo: Cmd-Z there is the typing's, not the board's. */
function history(kind: 'undo' | 'redo'): void | Promise<void> {
  const focused = document.activeElement
  if (focused instanceof HTMLInputElement || focused instanceof HTMLTextAreaElement) {
    document.execCommand(kind)
    return
  }
  return board[kind]()
}

/** The ids that are no screen: the theme steps own the look, the board its changes, Rust the measurement runner and the exit. */
const OTHER: Record<string, () => void | Promise<void>> = {
  'theme.scheme': cycleScheme,
  'theme.contrast': cycleContrast,
  'theme.accent.next': cycleAccent,
  'theme.density': cycleDensity,
  'edit.undo': () => history('undo'),
  'edit.redo': () => history('redo'),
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

export const COMMANDS = defineCommands(
  Object.fromEntries(
    ACTIONS.map((a) => [a.id, { label: a.label, group: a.menu, kind: 'Action', run: () => run(a.id) }]),
  ),
)

/** Lends the commands the layout's `navigate`. Mount once, inside the shell. */
export function useBindHost(navigate: (to: string) => void): void {
  useEffect(() => {
    host.navigate = navigate
  }, [navigate])
}

/** Runs the command of every menu item the user picks. Mount once, inside the shell. */
export function useNativeActions(): void {
  useEffect(() => {
    const off = listen<string>('lab-action', run)
    return () => void off.then((stop) => stop())
  }, [])
}
