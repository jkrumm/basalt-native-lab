/**
 * SPEC P5: the selection, one set of ids in one reducer. A click selects, Shift-click ranges from the anchor,
 * Cmd-click toggles. `cursor` is the last photo acted on: the info panel shows it and the arrows move from it. A photo
 * seen in the viewer becomes the selection, unless several are selected: those stay.
 */
export type Selection = { ids: ReadonlySet<string>; anchor: number | null; cursor: number | null }

export type SelectionAction =
  | { type: 'pick'; all: readonly string[]; index: number; shift?: boolean; toggle?: boolean }
  | { type: 'view'; all: readonly string[]; index: number }
  | { type: 'all'; all: readonly string[] }

export const EMPTY_SELECTION: Selection = { ids: new Set(), anchor: null, cursor: null }

export function selectionReducer(state: Selection, action: SelectionAction): Selection {
  if (action.type === 'all') {
    return { ids: new Set(action.all), anchor: state.anchor ?? 0, cursor: state.cursor ?? 0 }
  }
  const { all, index } = action
  const id = all[index]
  if (id === undefined) return state
  if (action.type === 'view' && state.ids.size > 1) return { ...state, cursor: index }
  const { shift, toggle } = action.type === 'pick' ? action : {}
  if (shift && state.anchor !== null) {
    const from = Math.min(state.anchor, index)
    const to = Math.max(state.anchor, index)
    return { ids: new Set(all.slice(from, to + 1)), anchor: state.anchor, cursor: index }
  }
  if (toggle) {
    const ids = new Set(state.ids)
    if (!ids.delete(id)) ids.add(id)
    return { ids, anchor: index, cursor: index }
  }
  return { ids: new Set([id]), anchor: index, cursor: index }
}
