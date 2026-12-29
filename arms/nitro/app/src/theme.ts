// The colour roles of the token sets (tokens/out), as far as the shell and the placeholders paint them. T1 to T5 are
// nl-nitro-text's.
import { useColorScheme, type ColorValue } from 'nitro-ui-renderer'
import themes from '../../../../tokens/out/themes.json'

export interface Roles {
  canvas: ColorValue
  ink: ColorValue
  accent: ColorValue
  onAccent: ColorValue
  muted: ColorValue
  /** Behind a thumbnail until it is there. */
  fill: ColorValue
  card: ColorValue
  inset: ColorValue
  field: ColorValue
}

const rolesOf = (id: 'light' | 'dark'): Roles => {
  const set = themes.sets.find((one) => one.id === id)
  if (!set) throw new Error(`tokens: no set ${id}`)
  return {
    canvas: set.roles['surface.canvas'],
    ink: set.roles['ink.ink'],
    accent: set.roles['brand.brand-fill'],
    onAccent: set.roles['brand.on-brand'],
    muted: set.roles['ink.ink-muted'],
    card: set.roles['surface.card'],
    inset: set.roles['surface.inset'],
    fill: set.roles['surface.inset'],
    field: set.roles['surface.field'],
  }
}

const roles = { light: rolesOf('light'), dark: rolesOf('dark') }

export function useRoles(): Roles {
  return roles[useColorScheme()]
}
