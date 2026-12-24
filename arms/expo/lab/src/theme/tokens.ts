// The generated token module of this arm: tokens/out/themes.json (`make tokens`), read, never written.
import themes from '../../../../../tokens/out/themes.json';

export const THEMES = ['light', 'dark', 'light-contrast', 'dark-contrast'] as const;
export type ThemeName = (typeof THEMES)[number];

/** The token set's own brand is the default accent; the others are the shipped presets. */
export const DEFAULT_ACCENT = 'blue';

const set = (theme: string) => {
  const found = themes.sets.find((one) => one.id === theme);
  if (!found) throw new Error(`themes.json has no set ${theme}`);
  return found;
};

const roles = (theme: string) => set(theme).roles as Record<string, string>;
const scalars = set('light').scalars as Record<string, { value: unknown; unit?: string }>;

export const ACCENTS = [
  DEFAULT_ACCENT,
  ...new Set(Object.keys(roles('light')).flatMap((role) => (role.startsWith('accent.') ? [role.split('.')[1]!] : []))),
];

/** Every colour role of the set, in the token file's order. The accent presets override some of them, they are no roles. */
export const ROLES = Object.keys(roles('light')).filter((role) => !role.startsWith('accent.'));

export const cssVariable = (role: string) => `--color-${role.replaceAll('.', '-')}`;

/** The role an accent preset's key replaces: `brand-fill` is `brand.brand-fill`, `chart-1` is `viz.chart-1`. */
function roleOf(key: string): string {
  if (key === 'info') return 'status.info';
  return key.startsWith('brand') ? `brand.${key}` : `viz.${key}`;
}

/** The variables an accent sets in one theme: every role any preset replaces, so switching back restores the set's own. */
export function accentVariables(theme: ThemeName, accent: string): Record<string, string> {
  const own = roles(theme);
  const variables: Record<string, string> = {};
  for (const name of Object.keys(own)) {
    if (!name.startsWith('accent.')) continue;
    const role = roleOf(name.split('.').slice(2).join('.'));
    variables[cssVariable(role)] = own[`accent.${accent}.${role.split('.')[1]}`] ?? own[role]!;
  }
  return variables;
}

export const roleColor = (theme: ThemeName, role: string) => roles(theme)[role]!;

const points = (id: string) => {
  const scalar = scalars[id]!;
  return Number(scalar.value) * (scalar.unit === 'rem' ? 16 : 1);
};

export const RADIUS_CARD = points('radius.card');
/** Tailwind's spacing unit in points: the set's `space`, three quarters of it when compact. */
export const SPACING = { compact: points('space') * 0.75, regular: points('space') } as const;

export const TYPE_SCALE = (['micro', 'xs', 'sm', 'md', 'base', 'lg', 'display'] as const).map((id) => ({
  id,
  size: points(`text.${id}.size`),
}));
