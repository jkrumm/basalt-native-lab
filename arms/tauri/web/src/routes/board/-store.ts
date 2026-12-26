/**
 * What the page holds about the board beside the core's data: the card the keyboard acts on, the card being renamed
 * and the card to scroll to.
 */
import { useSyncExternalStore } from 'react'

export type View = {
  selected: number | null
  editing: number | null
  /** The card to scroll to, as `Board`'s `reveal` takes it. */
  reveal: string | undefined
  /** The card whose date or estimate is being asked for. */
  dialog: { kind: 'due' | 'estimate'; id: number } | null
  /** The columns shown smallest estimate first; a view over the core's order, which stays as it is. */
  sortByEstimate: boolean
}

let view: View = { selected: null, editing: null, reveal: undefined, dialog: null, sortByEstimate: false }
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
  /** `Board` scrolls when the id changes, so it is passed `undefined` first: the same card can be asked for again. */
  reveal: (id: number): void => {
    set({ selected: id, reveal: undefined })
    setTimeout(() => set({ reveal: String(id) }))
  },
  ask: (kind: 'due' | 'estimate', id: number): void => set({ selected: id, dialog: { kind, id } }),
  closeDialog: (): void => set({ dialog: null }),
  toggleSort: (): void => set({ sortByEstimate: !view.sortByEstimate }),
  /** Called when the Board unmounts: a reveal it has scrolled to is not held for its next mount. */
  clearReveal: (): void => {
    if (view.reveal) set({ reveal: undefined })
  },
}

export function subscribeBoardView(listener: () => void): () => void {
  listeners.add(listener)
  return () => listeners.delete(listener)
}

export function useBoardView<T>(read: (view: View) => T): T {
  return useSyncExternalStore(
    subscribeBoardView,
    () => read(view),
  )
}
