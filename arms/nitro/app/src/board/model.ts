// The board over the core (B7): every change is one core operation, and undo and redo step through the core's own history
// (B6). Nothing but the selection, the open edit and a message lives only here. Pure: tested without the app.
import type { LabCard, LabColumn } from 'app-labnative'

export interface BoardCore {
  columns(): LabColumn[]
  cards(columnId: number): LabCard[]
  moveCard(id: number, toColumn: number, position: number): void
  renameCard(id: number, title: string): void
  duplicateCard(id: number): void
  deleteCard(id: number): void
  undo(): boolean
  redo(): boolean
}

export interface BoardState {
  columns: LabColumn[]
  cards: Record<number, LabCard[]>
  selected?: number
  editing?: number
  /** A card the board is asked to scroll to. */
  reveal?: number
  /** The last core call failed: what the screen says. */
  notice?: string
}

export type Board = ReturnType<typeof createBoard>

/** Throws when the core cannot be read at launch. */
export function createBoard(core: BoardCore) {
  const columns = core.columns()
  let state: BoardState = { columns, cards: Object.fromEntries(columns.map((c) => [c.id, core.cards(c.id)])) }
  const listeners = new Set<() => void>()
  /** The edit a step closed: its field still reports its old text as it unmounts, which would revert the step. */
  let discarded: number | undefined

  const set = (next: Partial<BoardState>) => {
    state = { ...state, ...next }
    listeners.forEach((listener) => listener())
  }
  /** A core call that throws leaves the board as it was and says so. */
  const attempt = (notice: string, run: () => void): boolean => {
    try {
      run()
      return true
    } catch (error) {
      console.error(`board: ${String(error)}`)
      set({ notice })
      return false
    }
  }
  const reload = () =>
    attempt('The board could not be read back from the core.', () =>
      set({ cards: Object.fromEntries(state.columns.map((c) => [c.id, core.cards(c.id)])), notice: undefined }),
    )
  const change = (run: () => void) => {
    if (attempt('The change was not saved.', run)) reload()
  }
  const step = (run: () => boolean) => {
    let moved = false
    if (!attempt('The step could not be applied.', () => void (moved = run())) || !moved) return
    discarded = state.editing
    set({ editing: undefined })
    reload()
  }
  const find = (id: number) => {
    for (const column of state.columns) {
      const card = state.cards[column.id]?.find((c) => c.id === id)
      if (card) return card
    }
    return undefined
  }

  /** `position` counts the target column without the moved card; past its end means its end. */
  const move = (id: number, toColumn: number, position: number) => {
    const card = find(id)
    const target = state.cards[toColumn]
    if (!card || !target) return
    const at = Math.max(0, Math.min(position, target.length - (card.columnId === toColumn ? 1 : 0)))
    // A move to where the card is adds no history entry in the core.
    if (card.columnId === toColumn && card.position === at) return
    change(() => core.moveCard(id, toColumn, at))
  }

  return {
    get: () => state,
    subscribe: (listener: () => void) => {
      listeners.add(listener)
      return () => void listeners.delete(listener)
    },
    card: find,
    move,
    /** A card dropped on a card takes its place. */
    dropOnCard(id: number, targetId: number) {
      const target = find(targetId)
      if (target && id !== targetId) move(id, target.columnId, target.position)
    },
    /** A card dropped on a column or its chip, or moved there from the menu, goes to its end. */
    moveToEnd(id: number, column: number) {
      move(id, column, Number.MAX_SAFE_INTEGER)
    },
    /** An empty or unchanged title leaves the card as it is. */
    rename(id: number, text: string) {
      const card = find(id)
      const title = text.trim()
      if (card && title && title !== card.title) change(() => core.renameCard(id, title))
    },
    duplicate(id: number) {
      if (find(id)) change(() => core.duplicateCard(id))
    },
    remove(id: number) {
      if (!find(id)) return
      change(() => core.deleteCard(id))
      if (state.editing === id) set({ editing: undefined })
    },
    undo: () => step(() => core.undo()),
    redo: () => step(() => core.redo()),
    /** A tap selects; a tap on the selected card edits its title (B3). */
    tap(id: number) {
      if (state.editing === id) return
      discarded = undefined
      set(state.selected === id ? { editing: id } : { selected: id, editing: undefined })
    },
    /** Ends the edit of `id` with the field's text. */
    commit(id: number, text: string) {
      if (id === discarded) {
        discarded = undefined
        return
      }
      this.rename(id, text)
      if (state.editing === id) set({ editing: undefined })
    },
    reveal(id: number | undefined) {
      set(id === undefined ? { reveal: undefined } : { reveal: id, selected: id, editing: undefined })
    },
  }
}
