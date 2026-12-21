/**
 * The commands of the arm: every id of `actions.json` once, run by the palette and by the native menu. A native item
 * emits its id as `lab-action`; `useNativeActions` finds it here. The key equivalents belong to the native menu
 * (`accelerator` in the table), so no command carries a chord: a second binding would fire the action twice.
 */
import { setScheme } from 'basalt-ui'
import { defineCommands } from 'basalt-ui/shell'
import { useEffect } from 'react'
import { ACTIONS, type ActionRow } from './actions'
import { invoke, listen } from './native'
import { react } from './port'

/** What the layout lends the commands; set while the shell is mounted. */
export const host = {
  navigate: (_to: string) => {},
}

function isDark(): boolean {
  const attr = document.documentElement.dataset['theme']
  return attr ? attr === 'dark' : window.matchMedia('(prefers-color-scheme: dark)').matches
}

export function toggleScheme(): void {
  setScheme(isDark() ? 'light' : 'dark')
}

/** The ids that are no screen: Rust owns the measurement runner and the exit, the page owns the scheme. */
const OTHER: Record<string, () => void> = {
  'scheme.toggle': toggleScheme,
  'lab.run-measurement': () => void invoke('lab_run_action', { id: 'lab.run-measurement' }),
  'app.quit': () => void invoke('lab_run_action', { id: 'app.quit' }),
}

function behaviour(action: ActionRow): () => void {
  const { route } = action
  if (route) return () => host.navigate(route)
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
