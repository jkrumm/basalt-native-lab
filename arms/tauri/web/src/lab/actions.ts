/**
 * The action table of the Tauri arm, read from the one file the native menu is built from
 * (`arms/tauri/actions.json`). The ids here and the ids of the menu are the same strings. A card action is declared
 * there once: id, title and, as `when`, when it is allowed; the card menu, the menu bar (and its keys), the palette
 * and the column menu all read it through here.
 */
import table from '../../../actions.json'

/** `board`: on the Board; `card`: on the Board with a card selected; `card-*`: that, and the card can move that way. */
export type When = 'board' | 'card' | 'card-up' | 'card-down' | 'card-left' | 'card-right'

export type ActionRow = {
  id: string
  label: string
  menu: string
  accelerator?: string
  /** A `screen.*` action opens this route. */
  route?: string
  /** Without it the action is always allowed. */
  when?: When
  /** The title while the action is on (a toggle). */
  activeLabel?: string
}

export const ACTIONS: readonly ActionRow[] = table.actions as readonly ActionRow[]
export const ACTION_IDS: readonly string[] = ACTIONS.map((a) => a.id)
/** What an action acts on: the card or, for `board`, the whole board. In table order. */
export const CARD_ACTIONS: readonly ActionRow[] = ACTIONS.filter((a) => a.when)
/** "Move to <column>", the card menu's direct move. */
export const moveToLabel = (column: string): string => table.moveToLabel.replace('{column}', () => column)

export function actionLabel(id: string, active = false): string {
  const action = ACTIONS.find((a) => a.id === id)
  if (!action) throw new Error(`no action ${id}`)
  return (active && action.activeLabel) || action.label
}

/** The card an action would act on: its place among its column's cards and its column's place on the board. */
export type CardPlace = { index: number; count: number; column: number; columns: number }

export type Situation = {
  onBoard: boolean
  /** A title is being edited or a card dialog is open. */
  busy: boolean
  /** The columns are shown by estimate: a step by the core's order would not match what is seen. */
  sorted: boolean
  card: CardPlace | null
}

export function allowed(action: ActionRow, at: Situation): boolean {
  const { when } = action
  if (!when) return true
  if (!at.onBoard || at.busy) return false
  if (when === 'board') return true
  const card = at.card
  if (!card) return false
  switch (when) {
    case 'card':
      return true
    case 'card-up':
      return !at.sorted && card.index > 0
    case 'card-down':
      return !at.sorted && card.index < card.count - 1
    case 'card-left':
      return card.column > 0
    case 'card-right':
      return card.column < card.columns - 1
  }
}
