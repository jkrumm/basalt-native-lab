// T1 to T5: the five choices of this launch and the system's Increase Contrast. Pure, so it is tested without the app.
import { INITIAL, type Settings } from './tokens'

export interface ThemeState {
  settings: Settings
  systemContrast: boolean
}

let state: ThemeState = { settings: INITIAL, systemContrast: false }
const listeners = new Set<() => void>()

export const getTheme = () => state

export const subscribeTheme = (listener: () => void) => {
  listeners.add(listener)
  return () => void listeners.delete(listener)
}

function change(next: ThemeState) {
  state = next
  listeners.forEach((listener) => listener())
}

export const choose = (next: Partial<Settings>) => change({ ...state, settings: { ...state.settings, ...next } })

export const setSystemContrast = (systemContrast: boolean) => change({ ...state, systemContrast })
