// P5: select mode. A tap toggles a photo while the mode is on; leaving it forgets the selection.
export interface Selection {
  selecting: boolean;
  ids: ReadonlySet<string>;
}

export type SelectionAction = { type: 'mode' } | { type: 'toggle'; id: string };

export const NO_SELECTION: Selection = { selecting: false, ids: new Set() };

export function selectionReducer(state: Selection, action: SelectionAction): Selection {
  if (action.type === 'mode') return { selecting: !state.selecting, ids: new Set() };
  if (!state.selecting) return state;
  const ids = new Set(state.ids);
  if (!ids.delete(action.id)) ids.add(action.id);
  return { selecting: true, ids };
}
