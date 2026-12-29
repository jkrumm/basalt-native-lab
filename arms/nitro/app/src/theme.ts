// The colour roles of the token sets (tokens/out), as far as the shell and the placeholders paint them. T1 to T5 are
// nl-nitro-text's.
import { useColorScheme, type ColorValue } from 'nitro-ui-renderer'
import themes from '../../../../tokens/out/themes.json'

export interface Roles {
  canvas: ColorValue
  ink: ColorValue
  accent: ColorValue
  muted: ColorValue
  /** Behind a thumbnail until it is there. */
  fill: ColorValue
}

const rolesOf = (id: 'light' | 'dark'): Roles => {
  const set = themes.sets.find((one) => one.id === id)
  if (!set) throw new Error(`tokens: no set ${id}`)
  return { canvas: set.roles['surface.canvas'], ink: set.roles['ink.ink'], accent: set.roles['brand.brand-fill'], muted: set.roles['ink.ink-muted'], fill: set.roles['surface.inset'] }
}

const roles = { light: rolesOf('light'), dark: rolesOf('dark') }

export function useRoles(): Roles {
  return roles[useColorScheme()]
}
