// The token sets (tokens/out/themes.json, `make tokens`), read, never written. Pure, so it is tested without the app.
import themes from '../../../../../tokens/out/themes.json'

export const SCHEMES = ['light', 'dark', 'system'] as const
export const CONTRASTS = ['on', 'off', 'system'] as const
export const GLASSES = ['on', 'solid'] as const
export const DENSITIES = ['compact', 'regular'] as const

export interface Settings {
  scheme: (typeof SCHEMES)[number]
  contrast: (typeof CONTRASTS)[number]
  accent: string
  glass: (typeof GLASSES)[number]
  density: (typeof DENSITIES)[number]
}

export type SetId = 'light' | 'dark' | 'light-contrast' | 'dark-contrast'

/** The token set's own brand is the default accent; the others are the shipped presets. */
export const DEFAULT_ACCENT = 'blue'

export const INITIAL: Settings = { scheme: 'system', contrast: 'system', accent: DEFAULT_ACCENT, glass: 'on', density: 'regular' }

/** T1 and T2 together pick one of the four sets. */
export function setId(settings: Settings, systemDark: boolean, systemContrast: boolean): SetId {
  const dark = settings.scheme === 'system' ? systemDark : settings.scheme === 'dark'
  const increased = settings.contrast === 'system' ? systemContrast : settings.contrast === 'on'
  return `${dark ? 'dark' : 'light'}${increased ? '-contrast' : ''}`
}

const set = (id: string) => {
  const found = themes.sets.find((one) => one.id === id)
  if (!found) throw new Error(`themes.json has no set ${id}`)
  return found
}

const ownRoles = (id: SetId) => set(id).roles as Record<string, string>

export const ACCENTS = [
  DEFAULT_ACCENT,
  ...new Set(Object.keys(ownRoles('light')).flatMap((role) => (role.startsWith('accent.') ? [role.split('.')[1]!] : []))),
]

/** Every colour role of a set, in the token file's order. The accent presets override some of them; they are no roles. */
export const ROLES = Object.keys(ownRoles('light')).filter((role) => !role.startsWith('accent.'))

/** A set's colours with the accent's preset over them (T3): `brand-fill` is `brand.brand-fill`, `chart-1` is `viz.chart-1`. */
export function rolesOf(id: SetId, accent: string): Record<string, string> {
  const own = ownRoles(id)
  const roles = Object.fromEntries(ROLES.map((role) => [role, own[role]!]))
  for (const [name, value] of Object.entries(own)) {
    const [kind, preset, key] = name.split('.')
    if (kind !== 'accent' || preset !== accent || !key) continue
    const role = key === 'info' ? 'status.info' : key.startsWith('brand') ? `brand.${key}` : `viz.${key}`
    roles[role] = value
  }
  return roles
}

const scalars = set('light').scalars as Record<string, { value: unknown; unit?: string }>

const points = (id: string) => {
  const scalar = scalars[id]
  if (!scalar) throw new Error(`themes.json has no scalar ${id}`)
  return Number(scalar.value) * (scalar.unit === 'rem' ? 16 : 1)
}

export const RADIUS = points('radius.card')

/** T5: the export has no density factor, so a control takes the row or the control height. */
export const CONTROL_HEIGHT = { regular: points('size.row-h'), compact: points('size.ctl-h') } as const

export const TYPE_SCALE = (['micro', 'xs', 'sm', 'md', 'base', 'lg', 'display'] as const).map((id) => ({
  id,
  size: points(`text.${id}.size`),
}))
