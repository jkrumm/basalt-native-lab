/**
 * What the page holds about the board beside the core's data: the card the keyboard acts on, the card being renamed
 * and the card to scroll to.
 */
import { useSyncExternalStore } from 'react'

export type View = { selected: number | null; editing: number | null; reveal: { id: number; nth: number } | null }

let view: View = { selected: null, editing: null, reveal: null }
const listeners = new Set<() => void>()

function set(next: Partial<View>): void {
  view = { ...view, ...next }
  for (const listener of listeners) listener()
}

export const boardView = {
  get: (): View => view,
  select: (id: number | null): void => {
    if (view.selected !== id) set({ selected: id })
  },
  edit: (id: number | null): void => set(id === null ? { editing: null } : { editing: id, selected: id }),
  reveal: (id: number): void => set({ selected: id, reveal: { id, nth: (view.reveal?.nth ?? 0) + 1 } }),
}

export function useBoardView<T>(read: (view: View) => T): T {
  return useSyncExternalStore(
    (listener) => {
      listeners.add(listener)
      return () => listeners.delete(listener)
    },
    () => read(view),
  )
}
