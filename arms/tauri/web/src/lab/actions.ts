/**
 * The action table of the Tauri arm, read from the one file the native menu is built from
 * (`arms/tauri/actions.json`). The ids here and the ids of the menu are the same strings.
 */
import table from '../../../actions.json'

export type ActionRow = {
  id: string
  label: string
  menu: string
  accelerator?: string
  /** A `screen.*` action opens this route. */
  route?: string
}

export const ACTIONS: readonly ActionRow[] = table.actions
export const ACTION_IDS: readonly string[] = ACTIONS.map((a) => a.id)
